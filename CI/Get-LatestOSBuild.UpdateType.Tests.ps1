# Pester 5+ tests validating Get-LatestOSBuild's classification of the "Update type"
# column scraped from the Microsoft release-health pages, following the fix for the
# Atom feed's 410 Gone response (see fix/atom-feed-410-update-type).
#
# Per Microsoft's own documentation on the release-health pages:
#   B          = 2nd week of month  -> Patch Tuesday / security release (not preview, not OOB)
#   C or D     = later week(s)      -> non-security preview release
#   OOB        = out-of-band release
#   (no letter, e.g. the initial RTM/availability row) -> not preview, not OOB
#
# This file is standalone and does not duplicate the broader per-version regression
# checks already covered by CI\WindowOSBuild.Tests.ps1.
#
# NOTE on "Servicing option" bullet separators (see the Context below): live-page data
# shows the bullet ("•") only appears when a build is concurrently serviced by more than
# one channel (e.g. Windows 11 24H2's LTSC + General Availability Channel while both are
# active, or Windows 10 21H2 before General Availability Channel servicing ended for it).
# Builds serviced by only one channel show that channel's name with no bullet. The
# "Servicing option is non-empty" invariant holds for every row; the "always contains a
# bullet" invariant does not, so it is verified here only via known multi-channel anchors.

BeforeDiscovery {
    # These have to be available during Pester's Discovery phase (they drive the
    # foreach loops below that generate Context/It blocks), so they cannot live in a
    # BeforeAll, which only runs during the later Run phase.

    # The six client OS/version combinations in scope for this audit.
    $script:Combos = @(
        @{ OSName = 'Win10'; OSVersion = '22H2'; BuildPrefix = '19045' }
        @{ OSName = 'Win10'; OSVersion = '21H2'; BuildPrefix = '19044' }
        @{ OSName = 'Win11'; OSVersion = '23H2'; BuildPrefix = '22631' }
        @{ OSName = 'Win11'; OSVersion = '24H2'; BuildPrefix = '26100' }
        @{ OSName = 'Win11'; OSVersion = '25H2'; BuildPrefix = '26200' }
        @{ OSName = 'Win11'; OSVersion = '26H1'; BuildPrefix = '28000' }
    )

    # Fixed historical anchor rows, hand cross-referenced against the live
    # Microsoft release-health pages on 2026-08-06:
    #   https://learn.microsoft.com/en-us/windows/release-health/release-information
    #   https://learn.microsoft.com/en-us/windows/release-health/windows11-release-information
    # These are already-published, non-editable historical rows (not the newest
    # releases), so they stay inside a "-LatestReleases 50" window for a long time.
    $script:Anchors = @(
        @{ OSName = 'Win10'; OSVersion = '22H2'; Build = '19045.4842'; Date = '2024-08-29'; KB = 'KB5041582'; UpdateType = '2024-08 D'; BulletExpected = $false }
        @{ OSName = 'Win10'; OSVersion = '21H2'; Build = '19044.4529'; Date = '2024-06-11'; KB = 'KB5039211'; UpdateType = '2024-06 B'; BulletExpected = $true }
        @{ OSName = 'Win11'; OSVersion = '23H2'; Build = '22631.3737'; Date = '2024-06-11'; KB = 'KB5039212'; UpdateType = '2024-06 B'; BulletExpected = $false }
        @{ OSName = 'Win11'; OSVersion = '24H2'; Build = '26100.4349'; Date = '2025-06-10'; KB = 'KB5060842'; UpdateType = '2025-06 B'; BulletExpected = $true }
        @{ OSName = 'Win11'; OSVersion = '25H2'; Build = '26200.7462'; Date = '2025-12-09'; KB = 'KB5072033'; UpdateType = '2025-12 B'; BulletExpected = $false }
        @{ OSName = 'Win11'; OSVersion = '26H1'; Build = '28000.1836'; Date = '2026-04-14'; KB = 'KB5083768'; UpdateType = '2026-04 B'; BulletExpected = $false }
    )

    # The initial availability ("RTM") row for each of the two newest versions carries
    # no B/C/D/OOB letter code at all. These confirm the blank case never surfaces as
    # "Unknown" either.
    $script:BlankUpdateTypeAnchors = @(
        @{ OSName = 'Win11'; OSVersion = '25H2'; Build = '26200.6584'; Date = '2025-09-30' }
        @{ OSName = 'Win11'; OSVersion = '26H1'; Build = '28000.1'; Date = '2026-02-10' }
    )
}

BeforeAll {
    Remove-Module WindowsOSBuild -Force -ErrorAction SilentlyContinue
    $ModulePath = (Get-Item $PSScriptRoot).Parent.FullName + '\WindowsOSBuild.psm1'
    Import-Module -Name $ModulePath -Force -ErrorAction Stop

    # Computes the expected Preview / Out-of-band classification from a raw
    # "Update type" cell value, using Microsoft's documented shorthand.
    Function Get-ExpectedClassification {
        Param (
            [AllowEmptyString()]
            [string]$UpdateType
        )

        If ([string]::IsNullOrWhiteSpace($UpdateType)) {
            # e.g. the initial availability / RTM row, which carries no letter code.
            Return [pscustomobject]@{ Preview = 'False'; OutOfBand = 'False' }
        }
        If ($UpdateType -match '\bOOB\b') {
            Return [pscustomobject]@{ Preview = 'False'; OutOfBand = 'True' }
        }
        If ($UpdateType -match '\b[CD]\b') {
            Return [pscustomobject]@{ Preview = 'True'; OutOfBand = 'False' }
        }
        If ($UpdateType -match '\bB\b') {
            Return [pscustomobject]@{ Preview = 'False'; OutOfBand = 'False' }
        }
        Return [pscustomobject]@{ Preview = 'False'; OutOfBand = 'False' }
    }
}

Describe 'Get-LatestOSBuild - Update type classification' {

    # -ForEach binds each hashtable's keys (OSName, OSVersion, BuildPrefix) as real
    # per-iteration variables available inside this Context and everything nested in
    # it (BeforeAll, It) — a plain `foreach` loop here would NOT work, because
    # Context/It bodies actually execute later in Pester's Run phase, after Discovery
    # (where a plain loop variable would have already been reset/lost).
    Context "<OSName> <OSVersion>" -ForEach $Combos {

        BeforeAll {
            $script:Results = Get-LatestOSBuild -OSName $OSName -OSVersion $OSVersion -LatestReleases 50
            $script:ExpectedBuildPrefix = $BuildPrefix
        }

        It 'returns at least one row' {
            @($script:Results).Count | Should -BeGreaterThan 0
        }

        It 'has a Build matching the expected build number prefix' {
            foreach ($row in $script:Results) {
                $row.Build | Should -Match "^$script:ExpectedBuildPrefix\.\d+$"
            }
        }

        It 'never classifies Preview or Out-of-band as Unknown (Assertion 4)' {
            foreach ($row in $script:Results) {
                $row.Preview | Should -Not -Be 'Unknown' -Because "raw Update type was '$($row.'Update type')' on build $($row.Build)"
                $row.'Out-of-band' | Should -Not -Be 'Unknown' -Because "raw Update type was '$($row.'Update type')' on build $($row.Build)"
            }
        }

        It 'classifies every row consistently with its Update type shorthand (Assertions 1-3)' {
            foreach ($row in $script:Results) {
                $expected = Get-ExpectedClassification -UpdateType $row.'Update type'
                $row.Preview | Should -Be $expected.Preview -Because "Update type '$($row.'Update type')' on build $($row.Build) should give Preview=$($expected.Preview)"
                $row.'Out-of-band' | Should -Be $expected.OutOfBand -Because "Update type '$($row.'Update type')' on build $($row.Build) should give Out-of-band=$($expected.OutOfBand)"
            }
        }

        It 'has a non-empty Servicing option for every row (Assertion 6, non-empty half)' {
            foreach ($row in $script:Results) {
                $row.'Servicing option' | Should -Not -BeNullOrEmpty -Because "build $($row.Build) must always report a servicing option"
            }
        }

        It 'has a well-formed KB article for every row' {
            foreach ($row in $script:Results) {
                $row.'KB article' | Should -Match '^KB\d+( / KB\d+)*$|^N/A$'
            }
        }
    }
}

Describe 'Get-LatestOSBuild - cross-reference against live Microsoft release-health pages (Assertion 5)' {

    It "matches the live page for <OSName> <OSVersion> build <Build>" -ForEach $Anchors {
        $results = Get-LatestOSBuild -OSName $OSName -OSVersion $OSVersion -LatestReleases 50
        $row = $results | Where-Object { $_.Build -eq $Build }

        $row | Should -Not -BeNullOrEmpty -Because "build $Build is expected to still be within the latest 50 releases"
        $row.'Availability date' | Should -Be $Date
        $row.'KB article' | Should -Be $KB
        $row.'Update type' | Should -Be $UpdateType
    }

    It "matches the live page's blank Update type (initial availability row) for <OSName> <OSVersion> build <Build>" -ForEach $BlankUpdateTypeAnchors {
        $results = Get-LatestOSBuild -OSName $OSName -OSVersion $OSVersion -LatestReleases 50
        $row = $results | Where-Object { $_.Build -eq $Build }

        $row | Should -Not -BeNullOrEmpty
        $row.'Availability date' | Should -Be $Date
        [string]::IsNullOrWhiteSpace($row.'Update type') | Should -BeTrue -Because 'the initial availability row carries no B/C/D/OOB letter code'
        $row.Preview | Should -Be 'False'
        $row.'Out-of-band' | Should -Be 'False'
    }
}

Describe 'Get-LatestOSBuild - Servicing option bullet separator (Assertion 6, multi-channel half)' {

    It 'contains a bullet separator only when the build is serviced by more than one channel' {
        foreach ($anchor in $script:Anchors) {
            $results = Get-LatestOSBuild -OSName $anchor.OSName -OSVersion $anchor.OSVersion -LatestReleases 50
            $row = $results | Where-Object { $_.Build -eq $anchor.Build }

            $row | Should -Not -BeNullOrEmpty

            $hasBullet = $row.'Servicing option' -match [char]0x2022
            $hasBullet | Should -Be $anchor.BulletExpected -Because "build $($anchor.Build) servicing option was '$($row.'Servicing option')'"
        }
    }
}

Describe 'Get-LatestOSBuild - filter parameters' {

    Context 'Win11 25H2' {
        It '-ExcludePreview never returns a row with Preview = True' {
            $rows = Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -LatestReleases 30 -ExcludePreview | Where-Object Preview -eq 'True'
            @($rows).Count | Should -Be 0
        }

        It '-PreviewOnly never returns a row where Preview is not True' {
            $rows = Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -LatestReleases 30 -PreviewOnly | Where-Object Preview -ne 'True'
            @($rows).Count | Should -Be 0
        }

        It '-OutOfBandOnly never returns a row where Out-of-band is not True' {
            $rows = Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -LatestReleases 30 -OutOfBandOnly | Where-Object 'Out-of-band' -ne 'True'
            @($rows).Count | Should -Be 0
        }
    }
}
