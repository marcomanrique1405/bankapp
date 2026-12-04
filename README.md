# BankApp

A backend banking application built with Java and Spring Boot.

## Desarrollo local en Windows

Para el editor, tareas, terminal y depuracion con F5, consulta [el entorno de VS Code](docs/vscode-local.md).

Desde PowerShell, en la carpeta del proyecto:

```powershell
.\local.ps1 setup  # Descarga Java 17 y PostgreSQL portatiles; crea .env
.\local.ps1 start  # Inicia PostgreSQL, ejecuta pruebas, compila e inicia el backend
.\local.ps1 test   # Ejecuta todas las pruebas y verifica el proyecto
.\local.ps1 status
.\local.ps1 stop
```

Si PowerShell bloquea scripts, ejecuta `powershell -ExecutionPolicy Bypass -File .\local.ps1 start` (o cambia `start` por la accion deseada). La primera preparacion y compilacion requieren Internet.

Swagger: http://localhost:8080/swagger-ui/index.html. Estado: http://localhost:8080/actuator/health.

Las herramientas, dependencias Maven, datos persistentes de PostgreSQL y logs se guardan en `.local/`, excluida de Git. Las credenciales locales se generan en `.env`, tambien excluido de Git. No borres `.local/pgdata` si quieres conservar los datos. Los puertos locales son 5432 (PostgreSQL) y 8080 (backend); deben estar libres. No ejecutes simultaneamente PostgreSQL portable y el contenedor Docker en el mismo puerto.

La rama de trabajo es `develop`. Este repositorio contiene la base del backend, entidades, migraciones, servicios de registro, seguridad y documentacion OpenAPI. Todavia no incluye interfaz web, controladores de registro/login ni operaciones bancarias HTTP. Que el backend arranque no significa que esas funciones pendientes esten implementadas.

Con Java 17 y PostgreSQL propios tambien puedes usar `mvnw.cmd`, exportando las variables de `.env` y activando `-Dspring.profiles.active=local`. Spring Boot no importa `.env` automaticamente; `local.ps1` lo hace antes de ejecutar Maven o Java.

## Project overview

BankApp is a portfolio project for practicing backend development and banking domain concepts. The codebase uses Spring Boot, Spring Security with JWT, PostgreSQL, and Docker.

## Development workflow

Development changes are integrated into the `develop` branch:

1. Create a new branch using the `task/` prefix.
2. Make a focused change and commit it with a descriptive message.
3. Open a pull request targeting `develop`.
4. Review and merge the pull request after the required checks pass.

For additional details, see [`docs/development-workflow.md`](docs/development-workflow.md).
