$ErrorActionPreference = 'Stop'
try {
    Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
    $flutterSdkRoot = $null
    $localPropertiesPath = Join-Path (Get-Location) 'android/local.properties'
    if (Test-Path -LiteralPath $localPropertiesPath) {
        $sdkLine = Get-Content -LiteralPath $localPropertiesPath | Where-Object { $_ -match '^flutter\.sdk=' } | Select-Object -First 1
        if ($sdkLine) {
            $flutterSdkRoot = ($sdkLine -split '=', 2)[1].Trim().Replace('\\', '\').Replace('\:', ':').Replace('\ ', ' ')
        }
    }
    if (-not $flutterSdkRoot) {
        $flutterEntry = (Get-Command flutter -CommandType Application | Select-Object -First 1).Source
        $flutterSdkRoot = Split-Path -Parent (Split-Path -Parent $flutterEntry)
    }
    $dartExecutable = Join-Path $flutterSdkRoot 'bin/cache/dart-sdk/bin/dart.exe'
    $flutterToolsSnapshot = Join-Path $flutterSdkRoot 'bin/cache/flutter_tools.snapshot'
    if (-not (Test-Path -LiteralPath $dartExecutable) -or -not (Test-Path -LiteralPath $flutterToolsSnapshot)) {
        throw '请先初始化 Flutter SDK：flutter doctor'
    }
    $env:FLUTTER_ROOT = $flutterSdkRoot
    Write-Host '启动调试：r 热重载，R 热重启，q 退出。'
    & $dartExecutable $flutterToolsSnapshot --no-version-check run --no-pub @args
    exit $LASTEXITCODE
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
