param(
    [Parameter(Mandatory = $true)]
    [string]$ApiBase
)

$root = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $root "api_config.json"

$content = @{
    apiBase = $ApiBase.TrimEnd('/')
} | ConvertTo-Json -Depth 3

Set-Content -Path $configPath -Value $content -Encoding UTF8
Write-Output "Created $configPath"
Write-Output "apiBase=$ApiBase"
