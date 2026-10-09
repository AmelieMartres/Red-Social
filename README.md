# Mingle

Red social hecha con **Flutter** y **Firebase**.

Esta guía explica, paso a paso, cómo instalar lo necesario en otra computadora con Windows, bajar el proyecto de GitHub y abrirlo en Visual Studio Code.

---

## Paso 1: Instalar los programas

Instalalos en este orden. En todos, aceptá las opciones que vienen por defecto.

### 1. Visual Studio Code (el editor)
1. Entrá a https://code.visualstudio.com/
2. Tocá **Download for Windows** y abrí el instalador.
3. Seguí con **Siguiente** hasta terminar.

### 2. Flutter (el framework de la app)
1. Entrá a https://docs.flutter.dev/get-started/install y elegí **Windows** y **Android**.
2. Descargá el archivo ZIP del SDK de Flutter.
3. Descomprimilo en `C:\src\flutter`. No lo pongas en *Archivos de programa*.
4. Agregalo al PATH, para que la terminal reconozca el comando `flutter`:
   - Apretá la tecla Windows y escribí **Editar las variables de entorno del sistema**.
   - Tocá **Variables de entorno**.
   - En *Variables de usuario*, seleccioná **Path** y tocá **Editar**.
   - Tocá **Nuevo**, pegá `C:\src\flutter\bin` y aceptá todo.
5. Cerrá y volvé a abrir cualquier terminal que tengas abierta.

### 3. Android Studio (trae las herramientas de Android)
1. Entrá a https://developer.android.com/studio y descargá el instalador.
2. Instalalo y abrilo. El asistente de la primera vez descarga el *Android SDK*: dejá todo por defecto y esperá a que termine.
3. Dentro de Android Studio andá a **More Actions → SDK Manager → pestaña SDK Tools**.
4. Marcá **Android SDK Command-line Tools (latest)** y tocá **Apply**.

### 4. Activar el Modo de desarrollador de Windows
*Configuración → Privacidad y seguridad → Para desarrolladores → Modo de desarrollador: activado.*

### 5. Aceptar licencias y verificar
Abrí una terminal nueva (PowerShell) y ejecutá:

```powershell
flutter doctor --android-licenses
```

Respondé `y` a todo. Después:

```powershell
flutter doctor
```

Tienen que aparecer tildes verdes en **Flutter** y **Android toolchain**. Si alguna línea sale con una X, el mismo mensaje indica qué falta.

---

## Paso 2: Instalar las extensiones de Visual Studio Code

1. Abrí VS Code.
2. Tocá el ícono de **Extensiones** en la barra izquierda (o `Ctrl+Shift+X`).
3. Buscá e instalá estas dos:
   - **Flutter** (de Dart Code)
   - **Dart** (de Dart Code, se instala sola junto con la anterior)

---

## Paso 3: Bajar el proyecto de GitHub

1. Abrí el enlace del repositorio:

   ```
   <PEGAR-ACÁ-EL-ENLACE-DE-GITHUB>
   ```

   Si el repositorio es privado, primero tenés que iniciar sesión en https://github.com/ con una cuenta que tenga acceso.
2. Tocá el botón verde **Code**.
3. Tocá **Download ZIP**.
4. Buscá el ZIP en *Descargas*, hacé clic derecho y elegí **Extraer todo**. Podés dejarlo, por ejemplo, en el Escritorio. La carpeta se va a llamar algo como `mingle_app-main`.

*(Alternativa con Git: instalá Git desde https://git-scm.com/downloads y ejecutá `git clone <enlace-del-repositorio>`.)*

---

## Paso 4: Abrir el proyecto en Visual Studio Code

1. En VS Code: **Archivo → Abrir carpeta**.
2. Elegí la carpeta que contiene el archivo `pubspec.yaml` (si al abrirla ves `pubspec.yaml` en la lista de archivos, es la correcta).
3. Abrí una terminal dentro de VS Code: **Terminal → Nueva terminal**.
4. Instalá las dependencias del proyecto:

   ```powershell
   flutter pub get
   ```

   Descarga todos los paquetes que usa la app. Los errores rojos de tipo *"Target of URI doesn't exist"* desaparecen después de este paso.

---

## Paso 5: Ejecutar la app

Elegí una de estas opciones:

**En un celular Android (recomendado):**
1. En el celular: *Ajustes → Acerca del teléfono* y tocá 7 veces **Número de compilación**.
2. Entrá a *Opciones de desarrollador* y activá **Depuración por USB**.
3. Conectalo a la PC con un cable y aceptá el aviso en el teléfono.
4. En la terminal de VS Code: `flutter run`

**En el navegador:**
```powershell
flutter run -d chrome
```

**En un emulador:** en Android Studio abrí **Device Manager**, creá un dispositivo y encendelo. Después `flutter run`.

---

## Paso 6: Generar el APK (opcional)

```powershell
flutter clean
flutter build apk --release
```

El archivo queda en:

```
build\app\outputs\flutter-apk\app-release.apk
```

La primera vez tarda varios minutos. Se pasa al celular y se instala.

---

## Archivos de Firebase

La app necesita estos dos archivos para conectarse a la base de datos. Verificá que estén en la carpeta:

- `lib/firebase_options.dart`
- `android/app/google-services.json`

Si faltan, copialos de la computadora original. No se pueden recrear sin acceso al proyecto de Firebase de Mingle.

**Login con Google:** en cada computadora nueva que compile el APK hay que agregar sus huellas **SHA-1** y **SHA-256** en la consola de Firebase (https://console.firebase.google.com → Configuración del proyecto → tu app Android → *Agregar huella digital*). Se obtienen con:

```powershell
cd android
.\gradlew signingReport
```

---

## Si algo falla

| Problema | Solución |
|---|---|
| `flutter` no se reconoce como comando | Volvé a revisar el PATH (Paso 1.2) y abrí una terminal nueva. |
| Errores rojos *"Target of URI doesn't exist"* | Ejecutá `flutter pub get`. |
| Falla al compilar | `flutter clean` y después `flutter pub get`. |
| El celular no aparece | Probá otro cable, aceptá la autorización en el teléfono y ejecutá `flutter devices`. |
| La primera compilación tarda muchísimo | Es normal (8 minutos o más). Las siguientes son rápidas. |
