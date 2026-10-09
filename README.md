# Mingle

Red social móvil y web hecha con Flutter (Dart) y Firebase. Incluye perfiles, feed, publicaciones (texto, imágenes, video, enlaces y encuestas), historias de 24 h, seguidores, chats, llamadas, notificaciones, buscador y privacidad (bloquear, reportar, cuenta pública o privada).

Este documento explica todo lo necesario para abrir, ejecutar y compilar el proyecto en otra computadora.

---

## Índice

1. [Qué hay que instalar](#1-qué-hay-que-instalar)
2. [Extensiones de Visual Studio Code](#2-extensiones-de-visual-studio-code)
3. [Obtener el proyecto](#3-obtener-el-proyecto)
4. [Archivos de configuración que no vienen en el código](#4-archivos-de-configuración-que-no-vienen-en-el-código)
5. [Configurar Firebase](#5-configurar-firebase)
6. [Configuración de Android](#6-configuración-de-android)
7. [Ejecutar la app](#7-ejecutar-la-app)
8. [Generar el APK](#8-generar-el-apk)
9. [Versión web y Netlify](#9-versión-web-y-netlify)
10. [iPhone (iOS)](#10-iphone-ios)
11. [Dependencias principales](#11-dependencias-principales)
12. [Estructura del proyecto](#12-estructura-del-proyecto)
13. [Problemas frecuentes](#13-problemas-frecuentes)
14. [Lista de verificación rápida](#14-lista-de-verificación-rápida)

---

## 1. Qué hay que instalar

Los pasos están escritos para **Windows** (PowerShell). En macOS y Linux los comandos de Flutter son los mismos.

| Herramienta | Para qué sirve | Descarga |
|---|---|---|
| **Git** | Bajar y guardar el código | https://git-scm.com/downloads |
| **Flutter SDK** (incluye Dart) | Framework de la app | https://docs.flutter.dev/get-started/install |
| **Visual Studio Code** | Editor de código | https://code.visualstudio.com/ |
| **Android Studio** | Trae el SDK de Android, el emulador y el JDK | https://developer.android.com/studio |
| **Google Chrome** | Probar la versión web | https://www.google.com/chrome/ |
| **Node.js** (LTS) | Hace falta para Firebase CLI | https://nodejs.org/ |
| **Firebase CLI** | Configurar Firebase desde la terminal | https://firebase.google.com/docs/cli |

### Versión de Flutter
Usá la misma versión con la que se desarrolló el proyecto. En la computadora original ejecutá `flutter --version` y anotá el resultado acá:

```
Flutter: (completar)
Dart:    (completar)
```

La versión mínima de Dart que pide el proyecto figura en `pubspec.yaml`, en `environment: sdk:`.

### Pasos de instalación

1. **Instalar Flutter** siguiendo la guía oficial (https://docs.flutter.dev/get-started/install). Agregá la carpeta `flutter\bin` a la variable de entorno `PATH`.
2. **Instalar Android Studio** y abrirlo una vez. En **More Actions → SDK Manager** instalá:
   - *Android SDK Platform* (la más reciente)
   - *Android SDK Build-Tools*
   - *Android SDK Command-line Tools (latest)*
   - *Android SDK Platform-Tools*
   
   El NDK lo descarga Gradle automáticamente la primera vez que compilás.
3. **Aceptar las licencias de Android:**
   ```powershell
   flutter doctor --android-licenses
   ```
4. **Activar el Modo de desarrollador de Windows** (necesario para que los plugins de Flutter creen enlaces simbólicos):
   *Configuración → Privacidad y seguridad → Para desarrolladores → Modo de desarrollador*.
5. **Instalar Firebase CLI y FlutterFire CLI:**
   ```powershell
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   ```
   Agregá al `PATH` la carpeta `%LOCALAPPDATA%\Pub\Cache\bin` para que funcione el comando `flutterfire`.
6. **Verificar todo:**
   ```powershell
   flutter doctor -v
   ```
   Tiene que aparecer tilde verde en Flutter, Android toolchain, Chrome y VS Code. Si algo falla, el propio comando indica qué falta.

> El proyecto usa **Java 17**. Android Studio ya trae un JDK compatible, y `flutter doctor` lo detecta solo.

---

## 2. Extensiones de Visual Studio Code

Abrí VS Code → pestaña Extensiones (`Ctrl+Shift+X`) e instalá:

| Extensión | Obligatoria | Enlace |
|---|---|---|
| **Flutter** (`Dart-Code.flutter`) | Sí | https://marketplace.visualstudio.com/items?itemName=Dart-Code.flutter |
| **Dart** (`Dart-Code.dart-code`) | Sí (se instala junto con Flutter) | https://marketplace.visualstudio.com/items?itemName=Dart-Code.dart-code |
| **Error Lens** (`usernamehw.errorlens`) | Opcional, muestra los errores en la misma línea | https://marketplace.visualstudio.com/items?itemName=usernamehw.errorlens |

Desde la terminal también se pueden instalar con:

```powershell
code --install-extension Dart-Code.flutter
code --install-extension Dart-Code.dart-code
```

---

## 3. Obtener el proyecto

Con Git:

```powershell
git clone <URL-DEL-REPOSITORIO> mingle_app
cd mingle_app
```

O copiá la carpeta `mingle_app` completa (sin las carpetas `build` y `.dart_tool`, que se regeneran) y abrila en VS Code con **Archivo → Abrir carpeta**.

Después instalá las dependencias:

```powershell
flutter pub get
```

Ese comando descarga todos los paquetes de `pubspec.yaml`. Si en VS Code ves errores del tipo *"Target of URI doesn't exist"*, es porque todavía no se ejecutó este paso.

---

## 4. Archivos de configuración que no vienen en el código

Estos archivos dependen de tu proyecto de Firebase. Si no están en la carpeta, hay que generarlos o copiarlos desde la computadora original:

| Archivo | Para qué | Cómo se obtiene |
|---|---|---|
| `lib/firebase_options.dart` | Conecta la app con Firebase en Android, web y iOS | `flutterfire configure` (ver sección 5) |
| `android/app/google-services.json` | Configuración de Firebase para Android | Se genera con `flutterfire configure` o se descarga desde la consola de Firebase |
| `ios/Runner/GoogleService-Info.plist` | Configuración de Firebase para iPhone | Se descarga desde la consola de Firebase (solo si compilás para iOS) |
| `android/local.properties` | Ruta del SDK de Android y de Flutter | Lo crea Flutter solo al abrir el proyecto; no se copia |

Si usás Git, conviene tener estos archivos en `.gitignore` o en un repositorio privado.

---

## 5. Configurar Firebase

Consola: https://console.firebase.google.com

### 5.1 Conectar la app

Dentro de la carpeta del proyecto:

```powershell
firebase login
flutterfire configure
```

Elegí el proyecto de Firebase de Mingle y marcá las plataformas **android**, **web** (y **ios** si corresponde). Esto crea `lib/firebase_options.dart` y `google-services.json`.

Guía oficial: https://firebase.google.com/docs/flutter/setup

### 5.2 Servicios que tienen que estar activados

En la consola de Firebase:

- **Authentication → Método de acceso:** activar *Correo electrónico/contraseña* y *Google*.
- **Firestore Database:** crear la base de datos.
- **Storage:** crear el bucket (fotos de perfil, imágenes, videos).
- **Cloud Messaging:** viene activado por defecto.

### 5.3 Reglas de Firestore

*Firestore Database → pestaña Reglas → pegar → Publicar.*

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {

    // Reserva de @usuario: se puede consultar uno puntual sin sesión
    // (el registro lo necesita), pero no listar todos
    match /usernames/{nombre} {
      allow get: if true;
      allow list: if false;
      allow create, update, delete: if request.auth != null;
    }

    // Perfiles: cada persona crea el suyo; cualquiera con sesión puede leerlos
    // y actualizarlos (seguir, bloquear y solicitudes modifican el perfil de otro)
    match /users/{uid} {
      allow read: if request.auth != null;
      allow create: if request.auth != null && request.auth.uid == uid;
      allow update: if request.auth != null;
      allow delete: if request.auth != null && request.auth.uid == uid;
    }

    // Todo lo demás (posts, comentarios, historias, chats, notificaciones, reportes...)
    match /{document=**} {
      allow read, write: if request.auth != null;
    }
  }
}
```

### 5.4 Reglas de Storage

*Storage → pestaña Reglas → pegar → Publicar.*

```
rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    match /{allPaths=**} {
      allow read, write: if request.auth != null;
    }
  }
}
```

### 5.5 Colecciones que usa la app

Se crean solas cuando la app guarda el primer dato:

- `users`: perfiles (la subcolección `users/{uid}/notificaciones` guarda los avisos)
- `usernames`: reserva de nombres de usuario únicos
- `posts`: publicaciones
- `historias`: historias de 24 horas
- Además hay colecciones para comentarios, chats y reportes.

Si la consola de Firebase o la app muestran un error con un enlace para **crear un índice**, abrí el enlace y confirmá. Es normal la primera vez que se usa una consulta compuesta.

### 5.6 Login con Google en Android

Hay que registrar las huellas digitales de la computadora que compila:

```powershell
cd android
.\gradlew signingReport
```

Copiá el **SHA-1** y el **SHA-256** de la variante `release` (o `debug` para pruebas) y agregalos en *Configuración del proyecto → Tus apps → app Android → Agregar huella digital*. Descargá de nuevo `google-services.json` y reemplazalo en `android/app/`.

> Cada computadora que compile tiene su propia clave de depuración, así que **cada PC nueva necesita sumar sus huellas** en Firebase para que el login con Google funcione.

### 5.7 Login con Google y dominio en web

En *Authentication → Configuración → Dominios autorizados*, agregá el dominio donde se publique la versión web (por ejemplo, el de Netlify). Sin esto, el inicio de sesión falla en la web publicada.

### 5.8 Notificaciones push (opcional)

La app ya muestra avisos dentro del celular cuando alguien da me gusta, comenta o comparte. Para recibir push **con la app cerrada** hay que desplegar una Cloud Function (carpeta `functions`, si está en el proyecto), lo que requiere el plan **Blaze** de Firebase. Después, en `lib/screens/notification_service.dart`, cambiá `usarFcmServidor` a `true`. Si no vas a usar la función, dejalo en `false`.

---

## 6. Configuración de Android

Estos cambios ya están hechos en el proyecto. Se detallan por si hay que rehacerlos.

### 6.1 `android/app/build.gradle.kts`

- `minSdk = 23` (lo piden Firebase y WebRTC)
- Java 17 en `compileOptions` y en `jvmTarget`
- Desugaring activado, que exige `flutter_local_notifications`:

```kotlin
android {
    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    defaultConfig {
        minSdk = 23
        // ...
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
```

### 6.2 `android/app/src/main/AndroidManifest.xml`

Permisos declarados antes de `<application>`:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
<uses-permission android:name="android.permission.CHANGE_NETWORK_STATE"/>
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
<uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
<uses-permission android:name="android.permission.VIBRATE"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>

<uses-feature android:name="android.hardware.camera" android:required="false"/>
<uses-feature android:name="android.hardware.microphone" android:required="false"/>
```

Sin los permisos de cámara y micrófono, las **llamadas** no pueden iniciar (las publicaciones e historias sí funcionan porque usan la app de cámara del teléfono).

---

## 7. Ejecutar la app

### En un celular Android (recomendado para probar llamadas)

1. En el celular: *Ajustes → Acerca del teléfono → tocar 7 veces "Número de compilación"* para activar las opciones de desarrollador.
2. *Opciones de desarrollador → activar Depuración por USB.*
3. Conectar por cable y aceptar la autorización en el teléfono.
4. Comprobar que aparece:
   ```powershell
   flutter devices
   ```
5. Ejecutar:
   ```powershell
   flutter run
   ```

### En un emulador

En Android Studio: *Device Manager → Create Device* y arrancá uno. Después `flutter run`. Las llamadas con cámara y micrófono funcionan mejor en un teléfono real.

### En el navegador (web)

```powershell
flutter run -d chrome
```

### Desde VS Code

Abrí `lib/main.dart`, elegí el dispositivo abajo a la derecha y presioná `F5`.

---

## 8. Generar el APK

```powershell
flutter clean
flutter pub get
flutter build apk --release
```

El archivo queda en:

```
build\app\outputs\flutter-apk\app-release.apk
```

- La **primera compilación tarda varios minutos** porque Gradle descarga todo. Las siguientes son más rápidas.
- Para APK más livianos, uno por arquitectura: `flutter build apk --release --split-per-abi`. El que sirve para casi todos los celulares actuales es `app-arm64-v8a-release.apk`.
- Para instalarlo: pasalo al teléfono (cable, Drive, WhatsApp) y abrilo, aceptando instalar apps de orígenes desconocidos. También se puede instalar con el celular conectado: `flutter install`.

### Para publicar en Google Play

El APK anterior se firma con la clave de depuración y sirve para pruebas y para repartir. Para Play Store hace falta una clave propia y un `.aab`:

```powershell
keytool -genkey -v -keystore mingle-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias mingle
flutter build appbundle --release
```

Guardá el archivo `.jks` y sus contraseñas en un lugar seguro: si se pierden, no se puede actualizar la app. Además hay que configurar `key.properties` y el bloque `signingConfigs` en `android/app/build.gradle.kts`. Guía oficial: https://docs.flutter.dev/deployment/android

Consola de Google Play: https://play.google.com/console

---

## 9. Versión web y Netlify

### Compilar

```powershell
flutter clean
flutter build web --release
```

El resultado queda en `build\web`.

### Subir a Netlify

1. Entrar a https://app.netlify.com/
2. En *Deploys*, arrastrar la carpeta **`build\web`** (no la carpeta del proyecto) a la zona de carga.

Si conectás un repositorio de Git en lugar de arrastrar la carpeta, el directorio de publicación tiene que ser `build/web` y el comando de compilación `flutter build web --release` (Netlify no trae Flutter instalado, por eso suele ser más simple subir `build/web` ya compilada).

### Para que no dé 404 al recargar

Creá el archivo `web/_redirects` (antes de compilar) con una sola línea:

```
/* /index.html 200
```

### Pantalla en blanco: qué revisar

1. Que se haya subido `build/web` y que adentro estén `index.html` y `main.dart.js`.
2. Que `build/web/index.html` tenga `<base href="/">`.
3. Que el dominio esté en los *Dominios autorizados* de Firebase Authentication.
4. Limpiar la caché: F12 → Application → Storage → *Clear site data*, y recargar con `Ctrl+Shift+R`.
5. Abrir la consola del navegador (F12 → Console) y mirar el error en rojo.

> En web, algunas funciones se comportan distinto: las notificaciones push con la app cerrada no están disponibles, y las llamadas dependen de los permisos del navegador.

---

## 10. iPhone (iOS)

El APK **no sirve para iPhone**. Para iOS hace falta:

- Una **Mac** con **Xcode** (https://developer.apple.com/xcode/) y CocoaPods (https://cocoapods.org/). Sin Mac se puede usar un servicio en la nube como Codemagic (https://codemagic.io/).
- Una cuenta de **Apple Developer** (de pago, alrededor de USD 99 por año): https://developer.apple.com/programs/
- Descargar `GoogleService-Info.plist` de Firebase y ponerlo en `ios/Runner/`.
- En `ios/Podfile`, `platform :ios, '13.0'` o superior.
- En `ios/Runner/Info.plist`, estas claves con un texto explicativo para el usuario:
  - `NSCameraUsageDescription`
  - `NSMicrophoneUsageDescription`
  - `NSPhotoLibraryUsageDescription`
- Para notificaciones push: cargar una clave **APNs** en Firebase (*Configuración del proyecto → Cloud Messaging*).
- Compilar:
  ```bash
  flutter build ipa
  ```
  Y repartir por TestFlight o App Store.

Alternativa sin costo: abrir la versión web en Safari y usar *Compartir → Agregar a pantalla de inicio*.

---

## 11. Dependencias principales

Todas se instalan con `flutter pub get`. La lista completa y las versiones exactas están en `pubspec.yaml`.

| Paquete | Uso en la app | Página |
|---|---|---|
| `firebase_core` | Inicializa Firebase | https://pub.dev/packages/firebase_core |
| `firebase_auth` | Registro e inicio de sesión | https://pub.dev/packages/firebase_auth |
| `cloud_firestore` | Base de datos en tiempo real | https://pub.dev/packages/cloud_firestore |
| `firebase_storage` | Fotos, imágenes y videos | https://pub.dev/packages/firebase_storage |
| `firebase_messaging` | Token para notificaciones push | https://pub.dev/packages/firebase_messaging |
| `flutter_local_notifications` | Avisos en el dispositivo | https://pub.dev/packages/flutter_local_notifications |
| `google_sign_in` | Iniciar sesión con Google | https://pub.dev/packages/google_sign_in |
| `flutter_webrtc` | Llamadas de audio y video | https://pub.dev/packages/flutter_webrtc |
| `video_player` | Reproducir videos de los posts | https://pub.dev/packages/video_player |
| `share_plus` | Compartir fuera de la app | https://pub.dev/packages/share_plus |

Para agregar un paquete nuevo: `flutter pub add nombre_del_paquete`.

Buscador de paquetes: https://pub.dev/

---

## 12. Estructura del proyecto

```
mingle_app/
├── android/                    Proyecto nativo de Android (Gradle, manifiesto)
│   └── app/
│       ├── build.gradle.kts    minSdk, Java 17, desugaring
│       ├── google-services.json
│       └── src/main/AndroidManifest.xml
├── ios/                        Proyecto nativo de iPhone
├── web/                        Archivos de la versión web (index.html, _redirects)
├── lib/
│   ├── main.dart               Punto de entrada, rutas y AuthGate
│   ├── firebase_options.dart   Generado por flutterfire configure
│   └── screens/                Pantallas y servicios de la app
│       ├── login.dart, registro.dart
│       ├── feed.dart           Feed, historias, tarjetas de publicación
│       ├── llamada_screen.dart Llamadas (WebRTC)
│       ├── chat_screen.dart, chats_list_screen.dart
│       ├── busqueda_screen.dart
│       ├── ajustes_privacidad_screen.dart
│       ├── mingle_utils.dart   Colores, avatares, utilidades comunes
│       ├── notification_service.dart
│       └── social_service.dart Seguir, bloquear, reportar, crear perfil
├── pubspec.yaml                Dependencias y versión de Dart
└── README.md
```

El flujo de entrada es: `main.dart` inicializa Firebase y las notificaciones → `AuthGate` mira si hay sesión → con sesión muestra la navegación principal; sin sesión, la pantalla de bienvenida con *Iniciar sesión* y *Crear cuenta*.

Colores de la marca (definidos en `mingle_utils.dart` como `MingleColors`): violeta y rosa neón, en degradado.

---

## 13. Problemas frecuentes

| Síntoma | Causa y solución |
|---|---|
| *Target of URI doesn't exist* en muchos archivos | Faltan paquetes. Ejecutar `flutter pub get` o `flutter pub add <paquete>`. |
| Errores de import en `main.dart` | Los archivos están en `lib/screens/`; los imports tienen que ser `screens/login.dart`, etc. |
| `Dependency ':flutter_local_notifications' requires core library desugaring` | Activar desugaring en `android/app/build.gradle.kts` (sección 6.1). |
| `missing or insufficient permissions` al registrarse o publicar | Reglas de Firestore o Storage sin publicar o vencidas (sección 5.3 y 5.4). |
| Las llamadas piden revisar permisos de cámara y micrófono | Faltan los permisos en `AndroidManifest.xml` o no se recompiló el APK (sección 6.2). |
| El login con Google funciona en una PC y en otra no | Falta registrar el SHA-1 y SHA-256 de esa PC en Firebase (sección 5.6). |
| Pantalla en blanco en Netlify | Subir `build/web`, revisar `base href`, dominios autorizados y la consola del navegador (sección 9). |
| `Unable to find git`, `flutter` no se reconoce | Flutter o Git no están en el `PATH`. Reiniciar la terminal tras instalar. |
| Gradle tarda muchísimo | Es normal la primera vez (8 minutos o más). Las siguientes compilaciones son rápidas. |
| Error raro después de cambiar versiones o paquetes | `flutter clean` y luego `flutter pub get`. |
| *App no instalada* al actualizar el APK | Desinstalar la versión anterior del celular y volver a instalar. Los datos están en Firebase, no se pierden. |
| Error de R8/ProGuard al compilar release | Probar `flutter build apk --release --no-shrink`. |

---

## 14. Lista de verificación rápida

- [ ] Git, Flutter, VS Code, Android Studio y Node.js instalados
- [ ] `flutter doctor -v` sin errores
- [ ] Licencias de Android aceptadas
- [ ] Extensiones *Flutter* y *Dart* instaladas en VS Code
- [ ] Proyecto abierto y `flutter pub get` ejecutado
- [ ] `lib/firebase_options.dart` y `android/app/google-services.json` presentes
- [ ] Authentication (Correo y Google), Firestore y Storage activados en Firebase
- [ ] Reglas de Firestore y Storage publicadas
- [ ] SHA-1 y SHA-256 de esta PC agregados en Firebase
- [ ] Permisos y desugaring configurados en Android
- [ ] `flutter run` abre la app en un dispositivo
- [ ] `flutter build apk --release` genera el APK
