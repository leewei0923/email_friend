param(
    [string]$KeytoolPath = 'keytool'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$signingDirectory = Join-Path $projectRoot 'private-signing'
$keystorePath = Join-Path $signingDirectory 'laixin-release.jks'
$base64Path = Join-Path $signingDirectory 'keystore.base64.txt'
$propertiesPath = Join-Path $projectRoot 'android/key.properties'

# Refuse to replace an existing identity, including partially completed setup.
if ((Test-Path -LiteralPath $signingDirectory) -or (Test-Path -LiteralPath $propertiesPath)) {
    throw 'Signing files already exist. Keep the existing key; do not regenerate it for an update.'
}
$keytool = (Get-Command $KeytoolPath -CommandType Application -ErrorAction Stop).Source

function New-SigningPassword {
    $bytes = New-Object byte[] 32
    $random = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $random.GetBytes($bytes)
        return [Convert]::ToBase64String($bytes)
    } finally {
        $random.Dispose()
    }
}

$storePassword = New-SigningPassword
$keyPassword = New-SigningPassword
$oldStorePassword = $env:LAIXIN_STORE_PASSWORD
$oldKeyPassword = $env:LAIXIN_KEY_PASSWORD
try {
    New-Item -ItemType Directory -Path $signingDirectory | Out-Null
    $env:LAIXIN_STORE_PASSWORD = $storePassword
    $env:LAIXIN_KEY_PASSWORD = $keyPassword
    & $keytool -genkeypair -noprompt -storetype JKS -keystore $keystorePath `
        -alias laixin -keyalg RSA -keysize 4096 -validity 10000 `
        -dname 'CN=Laixin' -storepass:env LAIXIN_STORE_PASSWORD -keypass:env LAIXIN_KEY_PASSWORD
    if ($LASTEXITCODE -ne 0) {
        throw 'keytool failed. Preserve any generated files and inspect the error before retrying.'
    }
    $encoding = New-Object System.Text.UTF8Encoding $false
    $properties = @(
        'storeFile=../private-signing/laixin-release.jks'
        "storePassword=$storePassword"
        'keyAlias=laixin'
        "keyPassword=$keyPassword"
    ) -join "`n"
    [IO.File]::WriteAllText($propertiesPath, "$properties`n", $encoding)
    [IO.File]::WriteAllText(
        $base64Path,
        [Convert]::ToBase64String([IO.File]::ReadAllBytes($keystorePath)),
        $encoding
    )
    Write-Host 'Release signing is ready. No passwords were printed.'
    Write-Host 'Back up private-signing/ and android/key.properties securely.'
    Write-Host 'Configure the four GitHub Actions secrets described in docs/android-release.md.'
} finally {
    $env:LAIXIN_STORE_PASSWORD = $oldStorePassword
    $env:LAIXIN_KEY_PASSWORD = $oldKeyPassword
}
