$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot
$java = Get-ChildItem "$projectRoot/.local/jdk-17*/bin/java.exe" | Select-Object -First 1
if (-not $java) { throw 'Run local.ps1 setup first.' }
$javaHome = (Split-Path (Split-Path $java.FullName)).Replace('\', '/')
$root = $projectRoot.Replace('\', '/')
$config = "$projectRoot/.vscode"
New-Item -ItemType Directory -Force $config | Out-Null
function Save-Json($Name, $Value) {
    $Value | ConvertTo-Json -Depth 20 | Set-Content "$config/$Name" -Encoding UTF8
}
$mavenSettings = "$root/.local/maven-settings.xml"
$xmlRoot = [System.Security.SecurityElement]::Escape($root)
@"
<settings xmlns="http://maven.apache.org/SETTINGS/1.2.0">
  <localRepository>$xmlRoot/.local/m2</localRepository>
</settings>
"@ | Set-Content $mavenSettings -Encoding UTF8
$settings = [ordered]@{
    'workbench.colorTheme' = 'One Dark Pro'
    'workbench.iconTheme' = 'icons'
    'workbench.startupEditor' = 'none'
    'window.title' = 'BankApp | ${activeEditorShort}${separator}${rootName}${separator}${appName}'
    'editor.fontFamily' = 'Cascadia Code, Consolas, monospace'
    'editor.fontSize' = 15
    'editor.lineHeight' = 24
    'editor.minimap.enabled' = $false
    'editor.bracketPairColorization.enabled' = $true
    'editor.guides.bracketPairs' = 'active'
    'editor.renderWhitespace' = 'selection'
    'editor.stickyScroll.enabled' = $true
    'editor.tabSize' = 4
    'files.encoding' = 'utf8'
    'files.eol' = "`n"
    'files.insertFinalNewline' = $true
    'files.trimTrailingWhitespace' = $true
    'files.autoSave' = 'off'
    'files.exclude' = @{ '**/.local' = $true; '**/target' = $true; '**/.classpath' = $true; '**/.project' = $true; '**/.settings' = $true }
    'search.exclude' = @{ '**/.local/**' = $true; '**/target/**' = $true; '**/.git/**' = $true; '**/.env' = $true }
    'files.watcherExclude' = @{ '**/.local/**' = $true; '**/target/**' = $true }
    'explorer.compactFolders' = $true
    'workbench.tree.indent' = 10
    'workbench.tree.renderIndentGuides' = 'onHover'
    'java.dependency.packagePresentation' = 'hierarchical'
    'java.configuration.runtimes' = @(@{ name = 'JavaSE-17'; path = $javaHome; default = $true })
    'java.configuration.updateBuildConfiguration' = 'automatic'
    'java.configuration.maven.userSettings' = $mavenSettings
    'java.import.exclusions' = @('**/.local/**', '**/target/**', '**/.git/**')
    'java.import.gradle.enabled' = $false
    'java.maven.downloadSources' = $true
    'java.debug.settings.hotCodeReplace' = 'auto'
    'java.test.config' = @{
        name = 'BankApp local'; workingDirectory = '${workspaceFolder}'
        envFile = '${workspaceFolder}/.env'; env = @{ SPRING_PROFILES_ACTIVE = 'local' }
        javaExec = "$javaHome/bin/java.exe"; preLaunchTask = 'BankApp: base de datos'
    }
    'java.test.defaultConfig' = 'BankApp local'
    'maven.executable.preferMavenWrapper' = $true
    'maven.executable.options' = "-s `"$mavenSettings`" -Dspring.profiles.active=local"
    'maven.terminal.useJavaHome' = $true
    'maven.terminal.customEnv' = @(@{ environmentVariable = 'JAVA_HOME'; value = $javaHome }, @{ environmentVariable = 'MAVEN_USER_HOME'; value = "$root/.local/maven-home" })
    'terminal.integrated.defaultProfile.windows' = 'BankApp PowerShell'
    'terminal.integrated.profiles.windows' = @{
        'BankApp PowerShell' = @{
            path = "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe"
            args = @('-NoLogo', '-NoProfile', '-NoExit', '-ExecutionPolicy', 'Bypass', '-File', "$root/scripts/dev-shell.ps1")
            icon = 'terminal-powershell'; overrideName = $true
        }
    }
    'terminal.integrated.cwd' = '${workspaceFolder}'
    'terminal.integrated.fontSize' = 14
    'terminal.integrated.scrollback' = 10000
    '[java]' = @{ 'editor.defaultFormatter' = 'redhat.java'; 'editor.formatOnSave' = $true; 'editor.tabSize' = 4 }
    '[yaml]' = @{ 'editor.defaultFormatter' = 'redhat.vscode-yaml'; 'editor.formatOnSave' = $true; 'editor.tabSize' = 2 }
    '[powershell]' = @{ 'editor.defaultFormatter' = 'ms-vscode.powershell'; 'editor.tabSize' = 4 }
}
# The Java extension bundles its own modern JVM. The application stays on 17.
$embeddedJava = Get-ChildItem "$env:USERPROFILE/.vscode/extensions/redhat.java-*/jre/*/bin/java.exe" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
if ($embeddedJava) { $settings['spring-boot.ls.java.home'] = (Split-Path (Split-Path $embeddedJava.FullName)).Replace('\', '/') }
Save-Json 'settings.json' $settings
$taskDefinitions = @(
    @('BankApp: iniciar', 'start'), @('BankApp: detener', 'stop'),
    @('BankApp: pruebas', 'test'), @('BankApp: compilar', 'build'),
    @('BankApp: estado', 'status'), @('BankApp: base de datos', 'db'),
    @('BankApp: preparar depuracion', 'debug-prepare')
)
$tasks = foreach ($definition in $taskDefinitions) {
    $task = [ordered]@{
        label = $definition[0]; type = 'process'
        command = "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe"
        args = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '${workspaceFolder}/local.ps1', $definition[1])
        options = @{ cwd = '${workspaceFolder}' }
        problemMatcher = @(); presentation = @{ reveal = 'always'; panel = 'shared'; clear = $true }
    }
    if ($definition[1] -eq 'build') { $task.group = @{ kind = 'build'; isDefault = $true } }
    if ($definition[1] -eq 'test') { $task.group = @{ kind = 'test'; isDefault = $true } }
    $task
}
Save-Json 'tasks.json' @{ version = '2.0.0'; tasks = @($tasks) }
Save-Json 'launch.json' @{
    version = '0.2.0'
    configurations = @(@{
        type = 'java'; name = 'BankApp: depurar (Java 17)'; request = 'launch'
        mainClass = 'com.marco.bankapp.BankappApplication'; projectName = 'bankapp'
        cwd = '${workspaceFolder}'; envFile = '${workspaceFolder}/.env'
        javaExec = "$javaHome/bin/java.exe"
        args = '--spring.profiles.active=local --server.address=127.0.0.1'
        console = 'integratedTerminal'; preLaunchTask = 'BankApp: preparar depuracion'
        shortenCommandLine = 'argfile'
    })
}
Save-Json 'extensions.json' @{
    recommendations = @('vscjava.vscode-java-pack', 'vmware.vscode-boot-dev-pack', 'redhat.vscode-yaml', 'ms-vscode.powershell', 'humao.rest-client', 'zhuangtongfa.material-theme', 'tal7aouy.icons')
}
Write-Host 'VS Code configured for BankApp. Reload its window after trusting this folder.'
