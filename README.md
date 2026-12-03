# Opervia Service Compliance

Aplicación Flutter para supervisar obligaciones operativas. En **Actividades** y **Casos** se muestran el estado, la sede, el responsable y el vencimiento en hora de Lima. Cuando la ejecución está lista, la tarjeta permite abrir la revisión de evidencias. Las excepciones sin envío aparecen como **Pendiente de envío**. La demo de incidencias está disponible desde el inicio de sesión.

Versión `0.7.0` (build `8`).

Desde **Activar cuenta con invitación**, pega el enlace de invitación de Opervia o su código, consulta los términos del piloto y crea la contraseña. La cuenta se habilita con `POST /api/v1/invitations/accept`.

## Requisitos y ejecución

- Flutter 3.47.9 y Dart 3.13.7.
- Para Android, Android SDK y un emulador o dispositivo. Para iOS, macOS y Xcode. Para Windows, Visual Studio con las herramientas de C++.

Desde la raíz del repositorio, con el backend local en el puerto 8080:

```sh
flutter pub get --enforce-lockfile
flutter devices
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8080
```

En el emulador Android, usa `http://10.0.2.2:8080` como URL del backend y selecciona el identificador del emulador con `-d`. En web, habilita el origen de Flutter en la configuración CORS del backend. Para un entorno compartido, pasa la URL HTTPS correspondiente.

```sh
flutter analyze
flutter test
```

## Organización

```text
lib/
  app/                  aplicación, tema y navegación
  core/network/         cliente HTTP compartido
  core/widgets/         estados y componentes comunes
  features/
    authentication/presentation/
    obligations/presentation/
    compliance/presentation/
    incidents/presentation/
```

Cada equipo puede añadir `data` y lógica propia dentro de su funcionalidad cuando la necesite. Mantener contratos entre módulos pequeños y evitar dependencias cruzadas innecesarias. `ApiClient` admite GET y POST, JSON, descarga de imágenes autenticadas, tiempo de espera y errores básicos. Su propietario debe llamar a `close()`.

## Contratos identificados en el backend

Para evaluar, usa una revisión de `serviceComplianceAPI` que incluya `reviewReady` en la proyección operativa y `caseVersion` en el detalle de revisión. Para entrar al área de supervisión necesitas una cuenta activa con rol `SUPERVISOR` en ese entorno.

| Método y ruta | Contrato observado |
| --- | --- |
| `POST /api/v1/auth/login` | Correo o documento en `identifier` y `password`. Devuelve los tokens y el rol. |
| `POST /api/v1/auth/refresh` | Rota los tokens. La sesión se guarda en almacenamiento seguro en móvil y se mantiene en memoria en web. |
| `POST /api/v1/auth/logout` | Revoca el token de renovación y cierra la sesión local. |
| `GET /api/v1/operational-obligations` | Obligaciones y conteos del alcance del supervisor, con filtros y paginación. |
| `GET /api/v1/operational-obligations/compliance-report` | Reporte de la sede del supervisor por periodo y servicio. Requiere la API v0.3.0. |
| `GET /api/v1/obligations/{id}/execution` | Obtiene la ejecución vinculada a una obligación. |
| `GET /api/v1/compliance-reviews/executions/{id}` | Consulta una ejecución enviada, su evidencia, excepciones e información faltante. |
| `POST /api/v1/compliance-reviews/executions/{id}/results` | Registra el resultado justificado con la versión de la ejecución revisada y la versión del caso. |
| `GET /api/v1/evidence/{id}/content` | Descarga la foto privada con autorización. |
| `GET /api/v1/compliance-cases/{id}/corrective-actions` | Carga las acciones del caso y los operarios elegibles. Requiere la API v0.4.0. |
| `POST /api/v1/compliance-cases/{id}/corrective-actions` | Asigna una acción con descripción, operario y fecha objetivo de Lima. |
| `GET /api/v1/corrective-actions/{id}/attention-submissions` | Consulta los envíos con evidencia y su fecha de registro. |
| `POST /api/v1/corrective-actions/{id}/return` y `/verify` | Devuelve o verifica la atención con motivo y versión vigente. |
| `GET /api/v1/compliance-cases/{id}/timeline` | Historial cronológico del caso con cursor y decisiones versionadas. |
| `GET` y `POST /api/v1/compliance-cases/{id}/observations` | Consulta el historial de versiones de observaciones y registra una nueva. |
| `POST /api/v1/client-observations/{id}/amendments` y `/reevaluations` | Corrige una observación por versión o vincula esa versión a una nueva decisión. |

## Trabajo en equipo y pendientes

Consulta la [estrategia de ramas](docs/development/branching-strategy.md), la [guía de contribución](CONTRIBUTING.md) y el [proceso de releases](docs/releases/release-process.md). El proyecto está en desarrollo inicial `0.x.y`; una versión `1.0.0` se reservará para una API pública estable.

GitHub Actions verifica el formato de `lib` y `test`, ejecuta `flutter analyze` y `flutter test` en pushes y PR usando Flutter 3.47.9. La integración con la API y las compilaciones móviles no forman parte de ese flujo todavía.

En **Reportes**, selecciona el periodo y el servicio para consultar obligaciones, resultados, excepciones y correctivas de tu sede. Los envíos pendientes de evaluación tienen un conteo propio. En **Casos**, abre una ejecución evaluada para gestionar correctivas, registrar o corregir observaciones y consultar el historial cronológico. Desde una observación puedes abrir una reevaluación vinculada a esa versión. Estos flujos necesitan una API que devuelva el identificador del caso en la revisión (v0.4.0).

Una cuenta **Administradora** abre el panel de cupos y usuarios. El panel permite invitar por rol y sede, reenviar o cancelar una invitación, y administrar acceso y estado de cuentas de la misma empresa. Requiere la API v0.5.0 para `GET /api/v1/user-administration`. La planificación aún requiere usar la API. Conserva los archivos de credenciales y firma fuera del repositorio.

La firma Android de producción aún no está configurada; antes de distribuir una versión release, el equipo debe configurar su propia clave fuera del repositorio.

## Verificación inicial

En la preparación inicial de Windows se ejecutaron `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build web` y `flutter build apk --debug`: todos finalizaron correctamente. El APK se generó en `build/app/outputs/flutter-apk/app-debug.apk`. Las pruebas cubren navegación y el cliente HTTP con mocks, no integración con la API; el APK aún no se ha probado en un dispositivo. `flutter doctor -v` detectó que faltan las Android SDK Command-line Tools y no pudo determinar el estado de las licencias; instálalas desde el SDK Manager de Android Studio y ejecuta `flutter doctor --android-licenses` para revisar y aceptar las que correspondan. Durante la compilación, Gradle utilizó licencias ya aceptadas para instalar los componentes Android necesarios. Chrome no se detectó, pero Edge sí está disponible. Para iOS es necesario verificar la compilación en macOS con Xcode.
