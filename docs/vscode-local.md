# Entorno BankApp en VS Code

La configuracion se limita a esta carpeta. No modifica la configuracion global de otros proyectos.

## Activar el editor

1. Confia unicamente en la carpeta del proyecto desde la barra **Restricted Mode / Trust this folder** de VS Code.
2. Ejecuta **Developer: Reload Window** desde `Ctrl+Shift+P`.
3. Espera a que Java importe `pom.xml`. La primera importacion descarga las fuentes de las dependencias.
4. Abre una terminal nueva: el perfil **BankApp PowerShell** carga Java 17, Maven, PostgreSQL y las variables de `.env`.

Se instalaron Java Extension Pack, Spring Boot Extension Pack, YAML, PowerShell y REST Client. El tema usa One Dark Pro y el paquete Icons ya instalados. `.local` y `target` quedan ocultos en el explorador y fuera de la busqueda; siguen existiendo en disco. El guardado es manual; Java se formatea al guardar.

## Acciones habituales

El explorador compacta carpetas consecutivas sin ramificaciones, como `com/marco/bankapp`, y usa menos sangria. Para navegar por paquetes en lugar de carpetas fisicas, usa el panel **JAVA PROJECTS**, configurado con paquetes jerarquicos. Si no aparece, abre `Ctrl+Shift+P` > **View: Open View...** > **Java Projects**. Esta vista requiere confiar en la carpeta y esperar la importacion de Java.

| Accion | Como ejecutarla |
| --- | --- |
| Backend en segundo plano | `Ctrl+Shift+P` > Tasks: Run Task > BankApp: iniciar |
| Detener backend y PostgreSQL | Tasks: Run Task > BankApp: detener |
| Compilar con pruebas | `Ctrl+Shift+B` |
| Todas las pruebas | Tasks: Run Task > BankApp: pruebas |
| Depurar con breakpoints | `F5` > BankApp: depurar (Java 17) |
| Ejecutar una prueba Java | Icono de Testing o Run Test junto al metodo |
| Comprobar salud por HTTP | Abre `requests/bankapp.http` y pulsa Send Request |
| Estado del servidor | Tasks: Run Task > BankApp: estado |

Antes de F5, una tarea detiene la instancia del JAR y prepara PostgreSQL para liberar el puerto 8080. Al detener la depuracion, PostgreSQL permanece activo. Termina una sesion de depuracion antes de iniciar otra instancia del backend. Los tests del editor tambien preparan PostgreSQL y cargan `.env` con el perfil `local`.

En la terminal integrada puedes usar `bank start`, `bank test`, `bank db`, `bank stop`, `java -version`, `mvn verify` y `psql`. Las variables solo se cargan en esa terminal; no se imprimen las credenciales. `psql` pedira la contrasena si la conexion la requiere.

Swagger: <http://127.0.0.1:8080/swagger-ui/index.html>. Salud: <http://127.0.0.1:8080/actuator/health>.

## Recrear la configuracion

```powershell
powershell -ExecutionPolicy Bypass -File .\local.ps1 setup
powershell -ExecutionPolicy Bypass -File .\scripts\configure-vscode.ps1
```

El generador escribe `.vscode/settings.json`, `launch.json`, `tasks.json`, `extensions.json` y `.local/maven-settings.xml` con las rutas reales de esta maquina. Esos archivos locales estan excluidos de Git; los scripts que los generan si pertenecen al proyecto. Vuelve a ejecutar el generador si cambia la ruta del proyecto o del JDK. Si se actualiza la extension Java, vuelve a ejecutarlo para actualizar la ruta de la JVM que usa el servidor de lenguaje de Spring.

La aplicacion y las pruebas usan Java 17. La extension Java incluye una JVM moderna para su propio servidor de lenguaje; esa JVM no cambia la version del proyecto. Maven utiliza el repositorio local `.local/m2`.

Los comandos del backend funcionan desde PowerShell aunque VS Code siga en modo restringido. Las tareas, la importacion Java y la depuracion del editor requieren confiar en la carpeta.
