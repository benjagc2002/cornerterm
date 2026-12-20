# Cornerterm

Terminal flotante y plegable para macOS anclada en la esquina inferior derecha de la pantalla.

## Qué es

Cornerterm vive como una pequeña pestaña negra en la esquina inferior derecha (sin ícono en el Dock ni en la barra de menú) que muestra el estado del último comando ejecutado:

- **Verde (`#7ee2a0`)**: lista o último comando terminado con éxito (con tiempo relativo).
- **Azul (`#8fb4ff`)**: comando en ejecución con contador en vivo (`m:ss`).
- **Rojo (`#ff7b72`)**: último comando falló con su código de salida (`falló (exit N)`).

Al hacer clic en la pestaña o pulsar el atajo global, se despliega hacia arriba un panel de 470 pt con una shell interactiva real (`$SHELL -l` sobre [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)), rama de Git y directorio actual en el encabezado, y chips de comandos guardados. Al plegarla, los procesos siguen corriendo en segundo plano sin notificaciones molestas.

## Atajos

- **`Control + ``** (backtick): desplegar / plegar Cornerterm globalmente (usa Carbon `RegisterEventHotKey`, sin permisos de Accesibilidad). Se puede cambiar en una sola constante: `HotkeyConfiguration.togglePanel` en `Sources/Cornerterm/System/GlobalHotkeyManager.swift`.
- **`Esc`**: plegar el panel (o cerrar el diálogo de guardar comando).
- **`⌘1` – `⌘9`**: ejecutar el comando guardado correspondiente.
- **`⌘N`**: guardar el comando actual o el último ejecutado (o clic en el chip `+`). Se persisten en `~/Library/Application Support/Cornerterm/commands.json`.
- **`⌘K`**: limpiar la terminal.
- **`⌘C`**: copiar la selección o, si no hay selección, copiar la salida visible.
- **`⌘V`**: pegar en la terminal.
- **`⌘Q`**: salir de Cornerterm (cuando está desplegada).

## Integración de shell (OSC 133)

Al abrir `zsh -l`, Cornerterm prepara un directorio `ZDOTDIR` temporal en `~/Library/Application Support/Cornerterm/shell-integration/` que carga tus archivos reales (`~/.zshenv`, `~/.zprofile`, `~/.zshrc`, `~/.zlogin`), restaura `ZDOTDIR` y registra hooks `preexec`/`precmd` con `add-zsh-hook` para emitir secuencias `OSC 133;C`, `OSC 133;D;<exit>` y `OSC 7`.

## Compilación y tests

Requisitos: macOS 14+, Xcode y [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen
xcodebuild -scheme Cornerterm -configuration Debug -destination 'platform=macOS' -derivedDataPath ./build build
```

Ejecutar los tests unitarios (almacén `commands.json`, parser `OSC 133` y utilidades de estado/Git):

```bash
xcodebuild -scheme Cornerterm -configuration Debug -destination 'platform=macOS' -derivedDataPath ./build test
```
