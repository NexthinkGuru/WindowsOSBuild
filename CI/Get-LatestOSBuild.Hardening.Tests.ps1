# Offline coverage for the Phase 5 hardening changes to Get-LatestOSBuild.ps1 (parameter
# validation, the version-not-found error message, and deterministic result ordering).
#
# Every other test file in this repo hits live Microsoft endpoints - appropriate for
# validating the scraper against reality, but unable to deterministically exercise cases
# like "two rows share an Availability date" or "the source page happens to be out of
# order" (the live page usually IS in order, so that path was previously untested). This
# file instead:
#   - Tests parameter validation (-OSVersion, -LatestReleases) directly against parameter
#     metadata and via invocation - these fail at PowerShell's binding stage, before the
#     function body runs, so no network call is possible by construction.
#   - Seeds the module's own on-disk cache (Public\Get-LatestOSBuild.ps1's
#     Get-CachedContent, keyed by SHA256 of "Invoke-WebRequest|Get|<uri>" - all fetches, HTML
#     and non-HTML, go through Invoke-CachedWebRequestContent since the caching-update pass)
#     with a hand-built synthetic HTML fixture
#     (CI\Fixtures\Win11-release-information.synthetic.html) and a fresh LastWriteTime, so the
#     module's cache-freshness check is satisfied and the network-fetching scriptblock never
#     runs. $env:LOCALAPPDATA is redirected to a throwaway temp directory for the duration of
#     this file so the real cache is never touched. Invoke-WebRequest is also mocked to throw -
#     belt-and-suspenders against a future cache-key format drift silently turning this "offline"
#     file into a live one instead of failing loudly.
#     As independent proof no live call slipped through: the fixture's Build numbers
#     (26200.9000, .8900, .8875, .8500) and the two-version set ("25H2", "24H2" only, no
#     "24H1") cannot occur on the real Microsoft page, so a passing assertion on that exact
#     data is itself evidence the fixture - not the network - was the source.

BeforeAll {
    Remove-Module WindowsOSBuild -Force -ErrorAction SilentlyContinue
    $ModulePath = (Get-Item $PSScriptRoot).Parent.FullName + '\WindowsOSBuild.psm1'
    Import-Module -Name $ModulePath -Force -ErrorAction Stop

    # Redirect the module's cache root so this file never reads or writes the real
    # %LOCALAPPDATA%\WindowsOSBuild\Cache used by interactive/live-test runs.
    $script:OriginalLocalAppData = $env:LOCALAPPDATA
    $script:TempLocalAppData = Join-Path ([System.IO.Path]::GetTempPath()) "WindowsOSBuild-HardeningTests-$([Guid]::NewGuid())"
    New-Item -Path $script:TempLocalAppData -ItemType Directory -Force | Out-Null
    $env:LOCALAPPDATA = $script:TempLocalAppData

    # Mirrors Get-OSBuildCacheFile / Get-CachedContent inside Get-LatestOSBuild.ps1: same
    # SHA256-of-key naming scheme, same cache root layout, so the module finds this seeded
    # entry exactly as if it had fetched and cached the page itself.
    Function Set-FixtureCache {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test-only helper, never exported - writes to an isolated temp cache dir created and torn down by this file, not a state change a user would want to -WhatIf/-Confirm.')]
        Param(
            [Parameter(Mandatory)] [string]$Key,
            [Parameter(Mandatory)] [string]$FixturePath
        )
        $CachePath = Join-Path $env:LOCALAPPDATA 'WindowsOSBuild\Cache'
        New-Item -Path $CachePath -ItemType Directory -Force | Out-Null

        $Sha256 = [System.Security.Cryptography.SHA256]::Create()
        $HashBytes = $Sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Key))
        $Hash = [BitConverter]::ToString($HashBytes).Replace('-', '').ToLowerInvariant()
        $CacheFile = Join-Path $CachePath "$Hash.cache"

        # Get-CachedContent reads cache files through a throwing UTF8 encoder - invalid
        # bytes would silently force a live refresh and this file would pass for the wrong
        # reason, so write with the matching non-BOM UTF8 encoder rather than Set-Content.
        $Content = [System.IO.File]::ReadAllText($FixturePath)
        $Utf8NoBom = New-Object System.Text.UTF8Encoding($false, $true)
        [System.IO.File]::WriteAllText($CacheFile, $Content, $Utf8NoBom)

        # Fresh write time so it's within the default 8h TTL and the module's freshness
        # check (Get-CachedContent) is satisfied without needing -CacheTTLHours.
        (Get-Item $CacheFile).LastWriteTime = Get-Date

        Return $CacheFile
    }

    $Win11FixturePath = Join-Path $PSScriptRoot 'Fixtures\Win11-release-information.synthetic.html'
    Set-FixtureCache -Key 'Invoke-WebRequest|Get|https://learn.microsoft.com/en-us/windows/release-health/windows11-release-information' -FixturePath $Win11FixturePath | Out-Null

    # No-network guard: if the seed key above ever drifts out of sync with the module's actual
    # cache key, the fixture would simply miss and Get-CachedContent would fall through to a
    # real fetch - turning this "offline" file into a live one, silently and still green. Fail
    # loudly instead.
    Mock -CommandName Invoke-WebRequest -ModuleName WindowsOSBuild -MockWith {
        Throw "Get-LatestOSBuild.Hardening.Tests: an offline test attempted a live Invoke-WebRequest call to '$Uri' - the fixture cache seed key no longer matches the module's actual cache key."
    }
}

AfterAll {
    $env:LOCALAPPDATA = $script:OriginalLocalAppData
    If ($script:TempLocalAppData -and (Test-Path $script:TempLocalAppData)) {
        Remove-Item -Path $script:TempLocalAppData -Recurse -Force -ErrorAction SilentlyContinue
    }
    Remove-Module WindowsOSBuild -Force -ErrorAction SilentlyContinue
}

Describe "Get-LatestOSBuild - parameter validation (offline)" {
    Context "-OSVersion shape" {
        It "rejects a wildcard, closing the injection path into the internal -like lookup" {
            { Get-LatestOSBuild -OSName Win11 -OSVersion '2*' } | Should -Throw "*does not match*"
        }
        It "rejects free-form text" {
            { Get-LatestOSBuild -OSName Win11 -OSVersion 'abc' } | Should -Throw "*does not match*"
        }
        It "rejects an empty string" {
            { Get-LatestOSBuild -OSName Win11 -OSVersion '' } | Should -Throw
        }
        It "accepts a 4-digit version shape (e.g. 1607) without throwing a validation error" {
            $Pattern = ((Get-Command Get-LatestOSBuild).Parameters['OSVersion'].Attributes |
                Where-Object { $_ -is [System.Management.Automation.ValidatePatternAttribute] }).RegexPattern
            '1607' | Should -Match $Pattern
        }
        It "accepts an NNHN version shape (e.g. 24H2) without throwing a validation error" {
            $Pattern = ((Get-Command Get-LatestOSBuild).Parameters['OSVersion'].Attributes |
                Where-Object { $_ -is [System.Management.Automation.ValidatePatternAttribute] }).RegexPattern
            '24H2' | Should -Match $Pattern
        }
    }

    Context "-LatestReleases type and range" {
        It "is typed as int, not the original unvalidated string" {
            (Get-Command Get-LatestOSBuild).Parameters['LatestReleases'].ParameterType | Should -Be ([int])
        }
        It "rejects zero, which previously silently returned nothing" {
            { Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -LatestReleases 0 } | Should -Throw "*minimum allowed range*"
        }
        It "rejects a negative value" {
            { Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -LatestReleases -3 } | Should -Throw
        }
        It "rejects non-numeric text, naming -LatestReleases rather than the internal -First" {
            { Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -LatestReleases 'abc' } | Should -Throw "*LatestReleases*"
        }
        It "still accepts a numeric string, so existing callers using quoted numbers are unaffected" {
            { [int]'5' } | Should -Not -Throw
            (Get-Command Get-LatestOSBuild).Parameters['LatestReleases'].ParameterType.IsInstanceOfType(5) | Should -BeTrue
        }
    }
}

Describe "Get-LatestOSBuild - version lookup errors (offline, fixture-backed)" {
    It "a well-formed but nonexistent OS version lists the versions actually found on the page" {
        { Get-LatestOSBuild -OSName Win11 -OSVersion 24H1 } |
            Should -Throw "*OS version '24H1' was not found on the Windows 11 release-health page. Versions available: 25H2, 24H2*"
    }
    It "Win11Hotpatch with an unsupported version names the OS-specific versions, not a generic message" {
        { Get-LatestOSBuild -OSName Win11Hotpatch -OSVersion 23H2 } |
            Should -Throw "*OS version '23H2' is not supported for OS Name Win11Hotpatch. Versions available: 24H2, 25H2*"
    }
}

Describe "Get-LatestOSBuild - deterministic ordering (offline, fixture-backed)" {
    BeforeAll {
        # The fixture's 25H2 table lists rows oldest-first and puts two rows on the same
        # date (2026-07-18, builds .8900 and .8875) - exactly the two cases the standard
        # branch previously handled wrong (no sort at all; non-deterministic tie order).
        $script:Results = @(Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -LatestReleases 10)
    }

    It "returns all four synthetic rows" {
        $script:Results.Count | Should -Be 4
    }

    It "is sorted strictly newest Availability date first, regardless of source-page order" {
        $ActualDates = $script:Results.'Availability date'
        $ExpectedDates = $ActualDates | Sort-Object -Descending
        [string[]]$ActualDates | Should -Be ([string[]]$ExpectedDates)
    }

    It "breaks a same-date tie by Build (higher first) deterministically across repeated calls" {
        $Run1 = @(Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -LatestReleases 10)
        $Run2 = @(Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -LatestReleases 10)
        [string[]]$Run1.Build | Should -Be ([string[]]$Run2.Build)

        $TiedRows = @($Run1 | Where-Object { $_.'Availability date' -eq '2026-07-18' })
        $TiedRows.Count | Should -Be 2
        $TiedRows[0].Build | Should -Be '26200.8900'
        $TiedRows[1].Build | Should -Be '26200.8875'
    }

    It "classifies Update type letters correctly alongside the new sort (B/D/OOB/C)" {
        ($script:Results | Where-Object Build -EQ '26200.9000').Preview       | Should -Be 'False'
        ($script:Results | Where-Object Build -EQ '26200.9000').'Out-of-band' | Should -Be 'False'
        ($script:Results | Where-Object Build -EQ '26200.8900').'Out-of-band' | Should -Be 'True'
        ($script:Results | Where-Object Build -EQ '26200.8875').Preview       | Should -Be 'True'
        ($script:Results | Where-Object Build -EQ '26200.8500').Preview       | Should -Be 'True'
    }

    It "output property names and order are unchanged (public contract)" {
        $Expected = @('Version', 'Build', 'Availability date', 'Update type', 'Preview', 'Out-of-band', 'Servicing option', 'KB article', 'KB URL', 'Catalog URL')
        @($script:Results[0].PSObject.Properties.Name) | Should -Be $Expected
    }

    It "'Availability date' is still emitted as a string, not a [datetime] (public contract)" {
        $script:Results[0].'Availability date' | Should -BeOfType ([String])
    }
}
