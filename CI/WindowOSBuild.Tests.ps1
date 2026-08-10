BeforeAll {
    $script:ArtifactCounter = 0
    Remove-Module WindowsOSBuild -Force -ErrorAction SilentlyContinue
    $Path =  (Get-Item $PsScriptRoot).parent.FullName + "\WindowsOSBuild.psm1"
    Import-Module -Name $Path -Force -Verbose -ErrorAction Stop

    # Function to check if a string contains a valid date in YYYY-MM-DD format, OR the
    # module's own documented "no date available" sentinel. Get-LatestOSBuild.ps1 sets
    # 'Availability date' = "0000-00-00" for the rare bare "KB#####-Security Update" rows
    # that carry no date in their title (see the Availability date comment in the Convert-
    # ParsedArray consumer) - that's intentional, not a parse failure, so a real date-shaped
    # sentinel must pass here rather than being indistinguishable from actually-bad data.
    Function Find-ValidDate {
        Param (
            [string]$InputString
        )
        # Trim whitespace from the input string
        $InputString = $InputString.Trim()

        If ($InputString -eq '0000-00-00') {
            Return $true
        }

        # Try to parse the date
        Try {
            [datetime]::ParseExact($InputString, "yyyy-MM-dd", $null) | Out-Null
            Return $true
        }
        Catch {
            Return $false
        }
    }

    Function Find-TrueOrFalse {
        Param (
            [object]$Value
        )
        # Return true if the value is $true, $false, OR the module's own documented
        # "Unknown" fallback. Get-LatestOSBuild.ps1's classification switch (see
        # Public\Get-LatestOSBuild.ps1's "Match the letter only" comment, and CLAUDE.md:
        # "Unrecognised/absent values degrade to 'Unknown' rather than guessing") is
        # deliberately conservative - an Update type letter outside B/C/D/OOB (for example
        # "A", seen on 2015-08 RTM-era rows) is meant to surface as Unknown, not a guess.
        # Treating that as a test failure would be asserting a stricter contract than the
        # module actually promises.
        Return $Value -eq $true -or $Value -eq $false -or $Value -eq 'Unknown'
    }
}

If ($PSVersionTable.PSVersion.Major -le 6) {
    Describe "PS - Get-LatestOSBuild" {

        AfterEach {
            If ($null -ne $Results) {
                $BuildFolder = If ($env:APPVEYOR_BUILD_FOLDER) {
                    $env:APPVEYOR_BUILD_FOLDER
                }
                Else {
                    Split-Path -Path $PSScriptRoot -Parent
                }

                $ArtifactPath = Join-Path $BuildFolder 'TestArtifacts'

                If (-not (Test-Path $ArtifactPath)) {
                    New-Item `
                        -Path $ArtifactPath `
                        -ItemType Directory `
                        -Force |
                        Out-Null
                }

                $FirstResult = $Results | Select-Object -First 1

                If ($FirstResult -and $FirstResult.Version) {
                    $VersionName = $FirstResult.Version -replace '^Version\s+', ''
                }
                Else {
                    $VersionName = 'Unknown'
                }

                $SafeName = $VersionName -replace '[^\w.-]', '_'

                If ($FirstResult.PSObject.Properties.Name -contains 'Hotpatch') {
                    $ReleaseType = 'Hotpatch'
                }
                Else {
                    $ReleaseType = 'Standard'
                }

                $FileName = "$ReleaseType-$SafeName-PS$($PSVersionTable.PSVersion.Major).json"
                $FilePath = Join-Path $ArtifactPath $FileName

                $Results |
                    ConvertTo-Json -Depth 10 |
                    Set-Content `
                        -Path $FilePath `
                        -Encoding UTF8
            }

            $Results = $null
        }

        Context "Win 10 (1507)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1507 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1507 (RTM) (OS build 10240)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^10240\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (1511)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1511 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1511 (OS build 10586)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^10586\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 / Server 2016 (1607)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1607 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1607 (OS build 14393)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^14393\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (1703)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1703 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1703 (OS build 15063)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^15063\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (1709)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1709 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1709 (OS build 16299)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^16299\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (1803)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1803 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1803 (OS build 17134)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^17134\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 / Server 2019 (1809)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1809 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1809 (OS build 17763)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^17763\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (1903)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1903 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1903 (OS build 18362)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^18362\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (1909)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1909 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1909 (OS build 18363)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^18363\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (2004)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 2004 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 2004 (OS build 19041)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^19041\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (20H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 20H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 20H2 (OS build 19042)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^19042\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (21H1)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 21H1 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 21H1 (OS build 19043)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^19043\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (21H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 21H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 21H2 (OS build 19044)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^19044\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 10 (22H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 22H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 22H2 (OS build 19045)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^19045\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 11 (21H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 21H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 21H2 (OS build 22000)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^22000\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 11 (22H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 22H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 22H2 (OS build 22621)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^22621\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 11 (23H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 23H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 23H2 (OS build 22631)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^22631\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 11 (24H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 24H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 24H2 (OS build 26100)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^26100\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 11 (25H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 25H2 (OS build 26200)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^26200\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Win 11 (26H1)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 26H1 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 26H1 (OS build 28000)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^28000\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Windows 11 Hotpatch (24H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win11Hotpatch -OSVersion 24H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 24H2 (OS build 26100)'
                $Results.Build | ForEach-Object {
                    ($_ -match '^26100\.\d+$' -or $_ -eq 'Security Update' -or $_ -eq 'Unknown') | Should -BeTrue
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Hotpatch | Should -Not -BeNullOrEmpty
                $Results.Baseline | Should -Not -BeNullOrEmpty
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Windows 11 Hotpatch (25H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Win11Hotpatch -OSVersion 25H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 25H2 (OS build 26200)'
                $Results.Build | ForEach-Object {
                    ($_ -match '^26200\.\d+$' -or $_ -eq 'Security Update' -or $_ -eq 'Unknown') | Should -BeTrue
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Hotpatch | Should -Not -BeNullOrEmpty
                $Results.Baseline | Should -Not -BeNullOrEmpty
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Server 2022 (21H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Server2022 -OSVersion 21H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 21H2 (OS build 20348)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^20348\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Server 2022 Hotpatch (21H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Server2022Hotpatch -OSVersion 21H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 21H2 (OS build 20348)'
                $Results.Build | ForEach-Object {
                    ($_ -match '^20348\.\d+$' -or $_ -eq 'Security Update' -or $_ -eq 'Unknown') | Should -BeTrue
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Hotpatch | Should -Not -BeNullOrEmpty
                $Results.Baseline | Should -Not -BeNullOrEmpty
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                # KNOWN GAP (tracked, not fixed in Phase 5 - see AGENT-RUNBOOK.md / commit history):
                # Get-LatestOSBuild.ps1's Hotpatch KB-article fallback ("Else { '' }") emits a bare
                # empty string when the calendar cross-reference has no match, instead of "N/A" like
                # every other missing-KB case in the module. This assertion is intentionally left
                # failing rather than silently loosened - it documents the inconsistency.
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Server 2025 (24H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Server2025 -OSVersion 24H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 24H2 (OS build 26100)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^26100\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Server 2025 Hotpatch (24H2)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName Server2025Hotpatch -OSVersion 24H2 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 24H2 (OS build 26100)'
                $Results.Build | ForEach-Object {
                    ($_ -match '^26100\.\d+$' -or $_ -eq 'Security Update' -or $_ -eq 'Unknown') | Should -BeTrue
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Hotpatch | Should -Not -BeNullOrEmpty
                $Results.Baseline | Should -Not -BeNullOrEmpty
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
        Context "Server SAC (1709)" {
            It "Results" {
                $Results = Get-LatestOSBuild -OSName ServerSAC -OSVersion 1709 -latestreleases 1000
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -BeGreaterThan 0
                $Results.Version | Should -Contain 'Version 1709 (OS build 16299)'
                $Results.Build | ForEach-Object {
                    $_ | Should -Match '^16299\.\d+$'
                }
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
    }
    Describe "PS - Get-CurrentOSBuild" {
        Context "Build only" {
            It "Results" {
                $Results = Get-CurrentOSBuild
                Start-Sleep -Seconds 5
                $Results.Count | Should -Be 1
            }
        }
        Context "Detailed" {
            It "Results" {
                $Results = Get-CurrentOSBuild -Detailed
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -Be 1
                $Results.Version | Should -Not -BeNullOrEmpty
                $Results.Build | Should -Not -BeNullOrEmpty
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
    }
    Describe "Code Signing Certificate Test - WindowsOSBuild.psm1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\WindowsOSBuild.psm1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - WindowsOSBuild.psd1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\WindowsOSBuild.psd1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - Get-CurrentOSBuild.ps1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\Public\Get-CurrentOSBuild.ps1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - Get-LatestOSBuild.ps1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\Public\Get-LatestOSBuild.ps1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - Import-HtmlAgilityPack.ps1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\Private\Import-HtmlAgilityPack.ps1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - WindowOSBuild.Tests.ps1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\CI\WindowOSBuild.Tests.ps1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
}
Else {
    Describe "PWSH - Get-LatestOSBuild" {

        AfterEach {
            If ($null -ne $Results) {
                $BuildFolder = If ($env:APPVEYOR_BUILD_FOLDER) {
                    $env:APPVEYOR_BUILD_FOLDER
                }
                Else {
                    Split-Path -Path $PSScriptRoot -Parent
                }

                $ArtifactPath = Join-Path $BuildFolder 'TestArtifacts'

                If (-not (Test-Path $ArtifactPath)) {
                    New-Item `
                        -Path $ArtifactPath `
                        -ItemType Directory `
                        -Force |
                        Out-Null
                }

                $FirstResult = $Results | Select-Object -First 1

                If ($FirstResult -and $FirstResult.Version) {
                    $VersionName = $FirstResult.Version -replace '^Version\s+', ''
                }
                Else {
                    $VersionName = 'Unknown'
                }

                $SafeName = $VersionName -replace '[^\w.-]', '_'

                If ($FirstResult.PSObject.Properties.Name -contains 'Hotpatch') {
                    $ReleaseType = 'Hotpatch'
                }
                Else {
                    $ReleaseType = 'Standard'
                }

                $FileName = "$ReleaseType-$SafeName-PS$($PSVersionTable.PSVersion.Major).json"
                $FilePath = Join-Path $ArtifactPath $FileName

                $Results |
                    ConvertTo-Json -Depth 10 |
                    Set-Content `
                        -Path $FilePath `
                        -Encoding UTF8
            }

            $Results = $null
        }

            Context "Win 10 (1507)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1507 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1507 (RTM) (OS build 10240)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^10240\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (1511)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1511 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1511 (OS build 10586)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^10586\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 / Server 2016 (1607)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1607 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1607 (OS build 14393)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^14393\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (1703)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1703 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1703 (OS build 15063)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^15063\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (1709)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1709 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1709 (OS build 16299)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^16299\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (1803)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1803 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1803 (OS build 17134)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^17134\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 / Server 2019 (1809)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1809 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1809 (OS build 17763)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^17763\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (1903)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1903 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1903 (OS build 18362)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^18362\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (1909)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 1909 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1909 (OS build 18363)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^18363\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (2004)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 2004 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 2004 (OS build 19041)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^19041\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (20H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 20H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 20H2 (OS build 19042)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^19042\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (21H1)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 21H1 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 21H1 (OS build 19043)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^19043\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (21H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 21H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 21H2 (OS build 19044)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^19044\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'Servicing option' | ForEach-Object { $_ -match "Ã¢â‚¬Â¢|â¢" } | Should -Not -Contain $true
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 10 (22H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win10 -OSVersion 22H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 22H2 (OS build 19045)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^19045\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 11 (21H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 21H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 21H2 (OS build 22000)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^22000\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 11 (22H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 22H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 22H2 (OS build 22621)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^22621\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 11 (23H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 23H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 23H2 (OS build 22631)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^22631\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 11 (24H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 24H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 24H2 (OS build 26100)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^26100\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 11 (25H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 25H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 25H2 (OS build 26200)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^26200\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Win 11 (26H1)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win11 -OSVersion 26H1 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 26H1 (OS build 28000)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^28000\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Windows 11 Hotpatch (24H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win11Hotpatch -OSVersion 24H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 24H2 (OS build 26100)'
                    $Results.Build | ForEach-Object {
                        ($_ -match '^26100\.\d+$' -or $_ -eq 'Security Update' -or $_ -eq 'Unknown') | Should -BeTrue
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Hotpatch | Should -Not -BeNullOrEmpty
                $Results.Baseline | Should -Not -BeNullOrEmpty
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Windows 11 Hotpatch (25H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Win11Hotpatch -OSVersion 25H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 25H2 (OS build 26200)'
                    $Results.Build | ForEach-Object {
                        ($_ -match '^26200\.\d+$' -or $_ -eq 'Security Update' -or $_ -eq 'Unknown') | Should -BeTrue
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Hotpatch | Should -Not -BeNullOrEmpty
                $Results.Baseline | Should -Not -BeNullOrEmpty
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Server 2022 (21H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Server2022 -OSVersion 21H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 21H2 (OS build 20348)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^20348\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Server 2022 Hotpatch (21H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Server2022Hotpatch -OSVersion 21H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 21H2 (OS build 20348)'
                    $Results.Build | ForEach-Object {
                        ($_ -match '^20348\.\d+$' -or $_ -eq 'Security Update' -or $_ -eq 'Unknown') | Should -BeTrue
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Hotpatch | Should -Not -BeNullOrEmpty
                $Results.Baseline | Should -Not -BeNullOrEmpty
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    # KNOWN GAP (tracked, not fixed in Phase 5 - see AGENT-RUNBOOK.md / commit history):
                    # Get-LatestOSBuild.ps1's Hotpatch KB-article fallback ("Else { '' }") emits a bare
                    # empty string when the calendar cross-reference has no match, instead of "N/A" like
                    # every other missing-KB case in the module. This assertion is intentionally left
                    # failing rather than silently loosened - it documents the inconsistency.
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Server 2025 (24H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Server2025 -OSVersion 24H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 24H2 (OS build 26100)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^26100\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Server 2025 Hotpatch (24H2)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName Server2025Hotpatch -OSVersion 24H2 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 24H2 (OS build 26100)'
                    $Results.Build | ForEach-Object {
                        ($_ -match '^26100\.\d+$' -or $_ -eq 'Security Update' -or $_ -eq 'Unknown') | Should -BeTrue
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Hotpatch | Should -Not -BeNullOrEmpty
                $Results.Baseline | Should -Not -BeNullOrEmpty
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
            Context "Server SAC (1709)" {
                It "Results" {
                    $Results = Get-LatestOSBuild -OSName ServerSAC -OSVersion 1709 -latestreleases 1000
                    Start-Sleep -Seconds 5
                    $Results.Build.Count | Should -BeGreaterThan 0
                    $Results.Version | Should -Contain 'Version 1709 (OS build 16299)'
                    $Results.Build | ForEach-Object {
                        $_ | Should -Match '^16299\.\d+$'
                    }
                    $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                    $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                    $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                    $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                    $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                    $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
                }
            }
    }
    Describe "PWSH - Get-CurrentOSBuild" {
        Context "Build only" {
            It "Results" {
                $Results = Get-CurrentOSBuild
                Start-Sleep -Seconds 5
                $Results.Count | Should -Be 1
            }
        }
        Context "Detailed" {
            It "Results" {
                $Results = Get-CurrentOSBuild -Detailed
                Start-Sleep -Seconds 5
                $Results.Build.Count | Should -Be  1
                $Results.Version | Should -Not -BeNullOrEmpty
                $Results.Build | Should -Not -BeNullOrEmpty
                $Results.'Availability date' | ForEach-Object { Find-ValidDate $_ } | Should -Not -Contain $false
                $Results.Preview | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Out-of-band' | ForEach-Object { Find-TrueOrFalse $_ } | Should -Not -Contain $false
                $Results.'Servicing option' | Should -Not -BeNullOrEmpty
                $Results.'KB article' | Should -Match "^KB\d+( / KB\d+)*$|^N/A$"
                $Results.'KB URL' | Should -Match "^\s*(https://support\.microsoft\.com(/([a-z]{2}-[a-z]{2}))?/.+)\s*$|^\s*N/A\s*$"
                $Results.'Catalog URL' | Should -Match "https://www.catalog.update.microsoft.com/Search.aspx\?q=KB\d+|^N/A$"
            }
        }
    }
    Describe "Code Signing Certificate Test - WindowsOSBuild.psm1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\WindowsOSBuild.psm1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - WindowsOSBuild.psd1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\WindowsOSBuild.psd1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - Get-CurrentOSBuild.ps1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\Public\Get-CurrentOSBuild.ps1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - Get-LatestOSBuild.ps1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\Public\Get-LatestOSBuild.ps1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - Import-HtmlAgilityPack.ps1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\Private\Import-HtmlAgilityPack.ps1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
    Describe "Code Signing Certificate Test - WindowOSBuild.Tests.ps1" {
        Context "File Signature Check" {
            It "Results" {
                $signature = Get-AuthenticodeSignature -FilePath "$((Split-Path -Path $PSScriptRoot -Parent).TrimEnd('\'))\CI\WindowOSBuild.Tests.ps1"
                $signature | Should -Not -BeNullOrEmpty
                $signature.SignatureType| Should -Be "Authenticode"
                $signature.Status | Should -Be "Valid"
            }
        }
    }
}
