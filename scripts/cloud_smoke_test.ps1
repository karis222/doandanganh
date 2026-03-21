param(
    [Parameter(Mandatory = $true)]
    [string]$ApiBase,

    [Parameter(Mandatory = $true)]
    [string]$ApiWriteKey,

    [string]$ProjectCode = "GBX-001",
    [int]$VersionNo = 1
)

$base = $ApiBase.TrimEnd('/')

Write-Output "[1/4] Health check..."
$health = Invoke-RestMethod -Method Get -Uri "$base/health"
$health | ConvertTo-Json -Depth 6

Write-Output "[2/4] Report read check..."
$reportUrl = "$base/api/report?project_code=$ProjectCode&version_no=$VersionNo"
$report = Invoke-RestMethod -Method Get -Uri $reportUrl
"items=" + ($report.items.Count)

Write-Output "[3/4] Write check..."
$payload = @{
    project_code = $ProjectCode
    version_no = $VersionNo
    runs = @(
        @{
            module = "motor_selection"
            input_payload = @{ source = "smoke_test" }
            result_payload = @{ ok = $true; ts = (Get-Date).ToString("o") }
        }
    )
} | ConvertTo-Json -Depth 10

$write = Invoke-RestMethod -Method Post -Uri "$base/api/calculation-runs" -Headers @{ "x-api-key" = $ApiWriteKey } -ContentType "application/json" -Body $payload
$write | ConvertTo-Json -Depth 6

Write-Output "[4/4] Done. Cloud API looks healthy."
