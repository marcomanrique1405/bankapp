param(
    [ValidateSet('setup', 'start', 'stop', 'test', 'build', 'status', 'serve', 'db', 'debug-prepare')]
    [string]$Action = 'start'
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$tools = Join-Path $PSScriptRoot '.local'
New-Item -ItemType Directory -Force $tools | Out-Null

function Invoke-Checked {
    param([string]$Executable, [string[]]$Arguments)
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Executable failed with exit code $LASTEXITCODE" }
}

if ($Action -eq 'setup') {
    if (-not (Get-ChildItem "$tools/jdk*/bin/java.exe" -ErrorAction SilentlyContinue)) {
        Invoke-Checked 'curl.exe' @('-fL', '--retry', '2', 'https://api.adoptium.net/v3/binary/latest/17/ga/windows/x64/jdk/hotspot/normal/eclipse', '-o', "$tools/jdk.zip")
        Expand-Archive -LiteralPath "$tools/jdk.zip" -DestinationPath $tools -Force
    }
    if (-not (Test-Path "$tools/pgsql/bin/pg_ctl.exe")) {
        Invoke-Checked 'curl.exe' @('-fL', '--retry', '2', 'https://get.enterprisedb.com/postgresql/postgresql-17.6-1-windows-x64-binaries.zip', '-o', "$tools/postgres.zip")
        Expand-Archive -LiteralPath "$tools/postgres.zip" -DestinationPath $tools -Force
    }
    if (-not (Test-Path '.env')) {
        $password = [Guid]::NewGuid().ToString('N')
        @("DB_HOST=127.0.0.1", "DB_PORT=5432", "DB_NAME=bankapp", "DB_USERNAME=bankapp", "DB_PASSWORD=$password") | Set-Content '.env' -Encoding ascii
    }
    Write-Host 'Ready. Run: .\local.ps1 start'
    exit 0
}

$jdk = Get-ChildItem "$tools/jdk*/bin/java.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $jdk -or -not (Test-Path "$tools/pgsql/bin/pg_ctl.exe") -or -not (Test-Path '.env')) {
    throw 'Run .\local.ps1 setup first.'
}
$env:JAVA_HOME = Split-Path (Split-Path $jdk.FullName)
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
# Keep Maven and its downloaded dependencies inside this workspace.
$env:MAVEN_USER_HOME = "$tools/maven-home"
Get-Content '.env' | ForEach-Object {
    if ($_ -match '^\s*([A-Z_]+)=(.*)$') { [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process') }
}
$pg = "$tools/pgsql/bin"
$data = "$tools/pgdata"
$mavenArguments = @("-Dmaven.repo.local=$tools/m2", '-B')

# This launcher is created through Windows management so the server survives
# closing the terminal (and the desktop agent's command process).
if ($Action -eq 'serve') {
    $app = Start-Process -FilePath $jdk.FullName -ArgumentList @('-jar', "`"$PSScriptRoot\target\bankapp-0.0.1-SNAPSHOT.jar`"", '--spring.profiles.active=local', '--server.address=127.0.0.1') -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -RedirectStandardOutput "$tools/app.log" -RedirectStandardError "$tools/app-error.log" -PassThru
    $app.Id | Set-Content "$tools/app.pid"
    $app.WaitForExit()
    exit $app.ExitCode
}

function Stop-BankApp {
    $pidFile = "$tools/app.pid"
    if (Test-Path $pidFile) {
        $appProcessId = [int](Get-Content $pidFile)
        $process = Get-CimInstance Win32_Process -Filter "ProcessId = $appProcessId"
        if ($process -and $process.CommandLine.Contains("$PSScriptRoot\target\bankapp-0.0.1-SNAPSHOT.jar")) {
            Stop-Process -Id $appProcessId
        }
        Remove-Item -LiteralPath $pidFile
    }
}
if ($Action -eq 'debug-prepare') { Stop-BankApp }
if ($Action -eq 'stop') {
    Stop-BankApp
    if (Test-Path "$data/PG_VERSION") {
        & "$pg/pg_ctl.exe" -D $data status *> $null
        if ($LASTEXITCODE -eq 0) { Invoke-Checked "$pg/pg_ctl.exe" @('-D', $data, 'stop', '-m', 'fast') }
    }
    exit 0
}
if ($Action -eq 'status') {
    & "$pg/pg_ctl.exe" -D $data status
    Invoke-RestMethod 'http://127.0.0.1:8080/actuator/health'
    exit 0
}
if (-not (Test-Path "$data/PG_VERSION")) {
    $passwordFile = "$tools/pg-password.tmp"
    try {
        [IO.File]::WriteAllText($passwordFile, $env:DB_PASSWORD)
        Invoke-Checked "$pg/initdb.exe" @('-D', $data, '-U', $env:DB_USERNAME, '--encoding=UTF8', '--locale=C', '--auth=scram-sha-256', "--pwfile=$passwordFile")
    } finally { Remove-Item -LiteralPath $passwordFile -ErrorAction SilentlyContinue }
}
& "$pg/pg_ctl.exe" -D $data status *> $null
if ($LASTEXITCODE -ne 0) {
    # Launch pg_ctl through Windows management, like the backend below. PostgreSQL
    # then inherits no console or pipe handles from this script, so a caller that
    # captures our output (a VS Code task, a redirect) does not hang waiting for it.
    # Readiness is checked with pg_isready: Start-Process -PassThru can report a
    # null ExitCode on Windows PowerShell, which looked like a failed start.
    $hidden = New-CimInstance -ClassName Win32_ProcessStartup -ClientOnly -Property @{ ShowWindow = [uint16]0 }
    $pgLauncher = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
        CommandLine = "`"$pg\pg_ctl.exe`" -D `"$data`" -l `"$tools\postgres.log`" -o `"-h 127.0.0.1 -p $env:DB_PORT`" start"
        CurrentDirectory = $PSScriptRoot
        ProcessStartupInformation = $hidden
    }
    if ($pgLauncher.ReturnValue -ne 0) { throw "Could not launch PostgreSQL: Windows error $($pgLauncher.ReturnValue)" }
    $pgReady = $false
    for ($attempt = 0; $attempt -lt 60; $attempt++) {
        & "$pg/pg_isready.exe" -h 127.0.0.1 -p $env:DB_PORT *> $null
        if ($LASTEXITCODE -eq 0) { $pgReady = $true; break }
        Start-Sleep -Seconds 1
    }
    if (-not $pgReady) { throw 'PostgreSQL did not start within 60 seconds. See .local/postgres.log.' }
}
$env:PGPASSWORD = $env:DB_PASSWORD
try {
    $databaseExists = & "$pg/psql.exe" -h $env:DB_HOST -p $env:DB_PORT -U $env:DB_USERNAME -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '$($env:DB_NAME.Replace("'", "''"))'"
    if ($LASTEXITCODE -ne 0) { throw 'Could not connect to PostgreSQL.' }
    if ($databaseExists -ne '1') {
        Invoke-Checked "$pg/createdb.exe" @('-h', $env:DB_HOST, '-p', $env:DB_PORT, '-U', $env:DB_USERNAME, $env:DB_NAME)
    }
} finally { Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue }

if ($Action -in @('db', 'debug-prepare')) {
    Write-Host 'PostgreSQL ready for BankApp.'
    exit 0
}

if ($Action -eq 'test') {
    Invoke-Checked "$PSScriptRoot/mvnw.cmd" ($mavenArguments + @('-Dspring.profiles.active=local', 'verify'))
    exit 0
}
if ($Action -eq 'build') {
    Invoke-Checked "$PSScriptRoot/mvnw.cmd" ($mavenArguments + @('-Dspring.profiles.active=local', 'package'))
    exit 0
}
try {
    $health = Invoke-RestMethod 'http://127.0.0.1:8080/actuator/health' -TimeoutSec 2
    if ($health.status -eq 'UP') { Write-Host 'Already running: http://localhost:8080/swagger-ui/index.html'; exit 0 }
} catch { }
Invoke-Checked "$PSScriptRoot/mvnw.cmd" ($mavenArguments + @('-Dspring.profiles.active=local', 'package'))
$launcher = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
    CommandLine = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSScriptRoot\local.ps1`" serve"
    CurrentDirectory = $PSScriptRoot
}
if ($launcher.ReturnValue -ne 0) { throw "Could not launch BankApp: Windows error $($launcher.ReturnValue)" }
for ($attempt = 0; $attempt -lt 60; $attempt++) {
    try {
        $health = Invoke-RestMethod 'http://127.0.0.1:8080/actuator/health' -TimeoutSec 2
        if ($health.status -eq 'UP') { Write-Host 'BankApp ready: http://localhost:8080/swagger-ui/index.html'; exit 0 }
    } catch { }
    Start-Sleep -Seconds 1
}
throw 'Startup timed out. See .local/app.log.'

