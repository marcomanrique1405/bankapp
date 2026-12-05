# Load only this project's tools and environment into the integrated terminal.
$projectRoot = Split-Path $PSScriptRoot
Set-Location $projectRoot
$java = Get-ChildItem "$projectRoot/.local/jdk-17*/bin/java.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
$maven = Get-ChildItem "$projectRoot/.local/maven-home/wrapper/dists" -Recurse -Filter mvn.cmd -ErrorAction SilentlyContinue | Select-Object -First 1
if ($java) { $env:JAVA_HOME = Split-Path (Split-Path $java.FullName) }
$toolPaths = @("$env:JAVA_HOME/bin", "$projectRoot/.local/pgsql/bin")
if ($maven) { $toolPaths += $maven.DirectoryName }
$env:PATH = ($toolPaths -join ';') + ';' + $env:PATH
$env:MAVEN_USER_HOME = "$projectRoot/.local/maven-home"
$env:SPRING_PROFILES_ACTIVE = 'local'
if (Test-Path "$projectRoot/.env") {
    Get-Content "$projectRoot/.env" | ForEach-Object {
        if ($_ -match '^\s*([A-Z_]+)=(.*)$') { [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process') }
    }
}
Set-Item Function:global:bank -Value ({ & "$projectRoot/local.ps1" @args }.GetNewClosure())
Set-Item Function:global:mvn -Value ({ & "$projectRoot/mvnw.cmd" "-Dmaven.repo.local=$projectRoot/.local/m2" @args }.GetNewClosure())
Write-Host 'BankApp | Java 17 | PostgreSQL | develop' -ForegroundColor Cyan
Write-Host 'bank start | bank test | bank stop | bank db | mvn verify'
