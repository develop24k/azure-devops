<#
.SYNOPSIS
    This script fetches test run outcome data for all test cases under a test plan

.DESCRIPTION
    Longer explanation of the script’s purpose, behavior, and any important
    implementation details that future maintainers should know.

.PARAMETER <PlanID>
    Test plan id for which data is needed.

.EXAMPLE
    PS> .\getTestRunData.ps1 45343
    Demonstrates a typical usage scenario.

.NOTES
    Author: Aseem Mathur
    Created: 2026-01-21
    Version: 1.0
    Dependencies: List any required modules or tools
    Notes: Add any additional context or warnings here.

.LINK
    https://learn.microsoft.com/powershell/
#>

$org = ""
$project = ""
$planId = $args[0]

$pat = ""   # Personal Access Token

$base64AuthInfo = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$pat"))
$headers = @{ Authorization = "Basic $base64AuthInfo" }

function Get-LeafSuites {
    param(
        [int]$planId,
        [int]$suiteId
    )

    # Get child suites
    $childUrl = "https://dev.azure.com/$org/$project/_apis/test/Plans/$planId/suites/$suiteId/suites"
    $child = Invoke-RestMethod -Uri $childUrl -Headers $headers -Method Get

    if ($child.value.Count -eq 0) {
        # No children → leaf suite
        return $suiteId
    }

    # Recurse into children
    $leafSuites = @()
    foreach ($c in $child.value) {
        $leafSuites += Get-LeafSuites -planId $planId -suiteId $c.id
    }
    return $leafSuites
}

# Step 1: Get top-level suites
$topUrl = "https://dev.azure.com/$org/$project/_apis/test/Plans/$planId/suites"
$top = Invoke-RestMethod -Uri $topUrl -Headers $headers -Method Get

$finalSuites = @()

foreach ($suite in $top.value) {

    # Step 2: Find all leaf suites under this suite
    $leafSuites = Get-LeafSuites -planId $planId -suiteId $suite.id

    foreach ($leaf in $leafSuites) {

        # Step 3: Check if leaf suite contains test cases
        $tcUrl = "https://dev.azure.com/$org/$project/_apis/test/Plans/$planId/suites/$leaf/testcases"
        $tc = Invoke-RestMethod -Uri $tcUrl -Headers $headers -Method Get

        if ($tc.value.Count -gt 0) {
            $finalSuites += $leaf
        }
    }
}

#$finalSuites

$results = @()

$suiteIds = $finalSuites

foreach ($suiteId in $suiteIds) {

    $url = "https://$org.visualstudio.com/$project/_apis/test/Plans/$planId/Suites/$suiteId/points?api-version=7.1-preview.2"
    $points = Invoke-RestMethod -Uri $url -Headers $headers -Method Get

    foreach ($p in $points.value) {
        $results += [PSCustomObject]@{
            SuiteId        = $suiteId
            TestPointId    = $p.id
            TestCaseId     = $p.testCase.id
            Outcome        = $p.outcome
            TestCaseName   = $p.testCase.name
            LastRunDate    = $p.lastResultDetails.dateCompleted
            Configuration  = $p.configuration.name
            Tester         = $p.assignedTo.displayName
        }
    }
}

# Write to CSV
$results | Export-Csv -Path "c:\temp\test_data.csv" -NoTypeInformation -Encoding UTF8