<p align="center">
  <img src="assets/ui/makeshift_christmas_logo.png" alt="MAKESHIFT CHRISTMAS" width="650">
</p>

<h1 align="center">MAKESHIFT CHRISTMAS</h1>

<p align="center">
  <strong>Una aventura navideña de terror, puzles y cambios inesperados.</strong>
</p>

<p align="center">
  <strong>SHIFT Game Jam 2026</strong> · <strong>Godot 4.7</strong> · <strong>3D / Primera persona</strong> · <strong>Windows</strong>
</p>

<p align="center">
  <a href="https://github.com/D0CTT/GameJamShift/releases">Descargar juego para Windows (.exe)</a> ·
  <a href="https://github.com/D0CTT/GameJamShift/issues">Reportar un error</a>
</p>

---

## Sobre el juego

**MAKESHIFT CHRISTMAS** es un videojuego en primera persona desarrollado en **Godot** por nuestro equipo para la **SHIFT Game Jam 2026**, organizada por el profesor de la asignatura **Desarrollo de Videojuegos e Inteligencia Artificial**. Combina exploración, resolución de puzles, terror navideño y combate dentro de un mundo 3D de estilo *low-poly*.

Todo comienza cuando el trineo de Santa Claus sufre un accidente en medio de un bosque nevado. Con Santa y Rudolph fuera de combate, un pequeño elfo tiene que improvisar soluciones para intentar salvar la Navidad. Lo que parece una aventura bastante inocente acaba convirtiéndose en algo mucho más extraño.

La idea del tema **SHIFT** está presente tanto en las mecánicas como en la historia: cambian los escenarios, el tono de la aventura y hasta la forma en la que se entiende al protagonista.

### Características

- **Cuatro niveles** con exploración, puzles, persecuciones y cinemáticas.
- **Entornos 3D en primera persona**, con una estética navideña *low-poly* y elementos de terror.
- **Interacción con objetos**: recoger, soltar, lanzar, combinar y colocar elementos del escenario.
- **Enemigos con comportamientos reactivos**, incluidos el Nutcracker y los jefes finales.
- **Combates por fases**, con ataques diferentes y barras de vida para los jefes.
- **Música y efectos de sonido** adaptados a cada momento de la aventura.
- **Guardado por puntos de control**, opción de continuar y menú de pausa.
- **Compatibilidad con teclado y ratón**, además de mandos DualSense y mandos genéricos compatibles.

## Niveles

| Nivel | Escenario | Descripción |
| --- | --- | --- |
| **1 — The Crash** | Bosque nevado | Explorar el accidente del trineo y reconstruir un muñeco de nieve para abrirse camino. |
| **2 — The Cabin** | Cabaña | Buscar objetos, decorar la cabaña, resolver puzles y sobrevivir al Nutcracker. |
| **3 — The Chase** | Sendero de montaña | Escapar de un perseguidor y abrir un portón utilizando una cadena. |
| **4 — The Summit** | Árbol de Navidad gigante | Ascender hasta la cima por una estructura de luces navideñas. |

<details>
<summary><strong>Mostrar spoilers de la historia</strong></summary>

La aventura cambia por completo cuando aparece el **elfo malvado**. El ascenso se convierte en un descenso, la identidad de **MAKESHIFT CHRISTMAS** da paso a **MAKE SHIT CHRISTMAS** y el objetivo deja de ser salvar la Navidad.

La historia termina con los combates contra **Santa Claus y Rudolph** y el desenlace **CHRISTMAS IS OVER**. Este giro representa nuestra interpretación principal del concepto *SHIFT*.

</details>

## Controles

### Teclado y ratón

| Acción | Control |
| --- | --- |
| Moverse | `W` `A` `S` `D` |
| Mirar alrededor | Ratón |
| Interactuar / recoger / colocar | `E` |
| Soltar un objeto | `Q` |
| Saltar | `Espacio` |
| Correr | `Shift` |
| Lanzar / atacar / disparar | Clic izquierdo |
| Pausar | `Esc` |
| Cadena del nivel 3 | Alternar `E` y `Q` |

### DualSense y mando genérico

| Acción | DualSense | Mando tipo Xbox / genérico |
| --- | --- | --- |
| Movimiento | Stick izquierdo | Stick izquierdo |
| Cámara | Stick derecho | Stick derecho |
| Interactuar / recoger / colocar | **□ Cuadrado** | **X** |
| Saltar | **✕ Cruz** | **A** |
| Soltar objetos | **○ Círculo** | **B** |
| Correr | **L3** | **LS** |
| Lanzar / atacar / disparar | **R2** | **RT** |
| Cadena del nivel 3 | **L2 / R2** | **LT / RT** |
| Pausar | **Options** | **Start** |

Algunas acciones dependen del objeto equipado o de la situación. La compatibilidad puede variar según el modelo de mando y el sistema operativo.

## Inteligencia artificial

Uno de los objetivos del proyecto era que los enemigos no dependieran únicamente de eventos fijos. Por eso implementamos varios comportamientos de **IA clásica de videojuegos**, utilizando reglas, detección del jugador y estados de comportamiento.

### Nutcracker — Nivel 2

El Nutcracker es el ejemplo más claro de esta idea. **Solo puede acercarse al jugador cuando no está siendo observado**.

1. Comprueba hacia dónde está mirando el jugador.
2. Si el Nutcracker está dentro de su campo de visión, permanece inmóvil.
3. Si el jugador aparta la mirada, espera brevemente y empieza a avanzar de forma lenta y silenciosa.
4. Intenta acercarse por detrás para activar un susto al alcanzar al jugador.
5. Después del primer encuentro, deja de perseguirlo.

Esta IA se basa en **cálculos vectoriales, comprobaciones de visibilidad y reglas de comportamiento**. No utiliza redes neuronales ni aprendizaje automático, y actualmente **no emplea `NavigationAgent3D`** para calcular rutas.

Su implementación principal se encuentra en `scripts/levels/level_02_cabin.gd`.

### Otros enemigos

- **Elfo perseguidor:** genera presión durante la huida del nivel 3.
- **Santa Claus y Rudolph:** utilizan patrones de ataque, temporizadores y cambios de fase durante los combates.

## Tecnologías utilizadas

| Elemento | Tecnología |
| --- | --- |
| Motor | **Godot 4.7** |
| Lenguaje | **GDScript** |
| Tipo de juego | **3D / Primera persona** |
| Renderizador | **Forward+** |
| Física | **Jolt Physics** |
| Resolución de referencia | **1920 × 1080** |
| Plataforma objetivo | **Windows x64** |
| Formatos de audio | **OGG y WAV** |

## Instalación y ejecución

### Ejecutar el proyecto desde Godot

Necesitas una versión compatible de **[Godot Engine](https://godotengine.org/download/)**, preferiblemente la utilizada para desarrollar el proyecto (**4.7**).

1. Clona el repositorio:

   ```bash
   git clone https://github.com/D0CTT/GameJamShift.git
   cd GameJamShift
   ```

2. Abre Godot e importa el archivo `project.godot`.
3. Deja que termine la importación de recursos.
4. Pulsa **F5** para iniciar el juego.

La escena principal se carga desde `res://scenes/main_menu.tscn`.

### Jugar en Windows (versión compilada disponible)

**El juego ya cuenta con un ejecutable para Windows en [GitHub Releases](https://github.com/D0CTT/GameJamShift/releases).** No es necesario instalar Godot para jugar.

1. Accede a **[Releases](https://github.com/D0CTT/GameJamShift/releases)**.
2. Descarga el archivo del juego publicado en la sección **Assets** de la versión disponible.
3. Si la descarga viene comprimida, descomprímela.
4. Ejecuta `MakeShiftChristmas.exe`. Si la publicación incluye archivos adicionales necesarios para el juego, mantenlos en la misma carpeta que el ejecutable.

## Exportación para Windows

El proyecto incluye un perfil de exportación en `export_presets.cfg` para **Windows Desktop x86_64**.

1. Instala las *Export Templates* de la misma versión de Godot.
2. En Godot, entra en **Proyecto → Exportar**.
3. Selecciona **Windows Desktop**.
4. Exporta el proyecto en modo *Release* como `build/MakeShiftChristmas.exe`.
5. Prueba el ejecutable fuera del editor para comprobar el audio, las interacciones, el guardado y las transiciones.

> El ejecutable de Windows se distribuye a través de **[GitHub Releases](https://github.com/D0CTT/GameJamShift/releases)** y no forma parte del historial de código del repositorio.

## Guardado de partida

El juego utiliza un sistema de **guardado por puntos de control**, no un guardado libre de posición exacta.

- **PLAY:** inicia una partida nueva.
- **CONTINUE:** recupera el progreso guardado, cuando está disponible.
- **ESC → RESUME:** vuelve al juego.
- **ESC → SAVE & MAIN MENU:** guarda el progreso y regresa al menú.

Al continuar una partida, algunas secuencias o tareas sin terminar pueden empezar de nuevo. El progreso se almacena en la carpeta de datos de usuario que gestiona Godot, mediante `user://makeshift_save.cfg`.

## Estructura del proyecto

```text
GameJamShift/
├── assets/                 # Imágenes, texturas, música y sonidos
├── scenes/                 # Niveles, interfaces y objetos
├── scripts/
│   ├── components/         # Componentes reutilizables e interacciones
│   ├── levels/             # Lógica de niveles, cinemáticas y combates
│   ├── managers/           # Estado global y gestión de niveles
│   ├── player/             # Movimiento y acciones del jugador
│   └── ui/                 # Menús y elementos de interfaz
├── shaders/                # Efectos gráficos
├── project.godot           # Configuración principal de Godot
└── export_presets.cfg      # Configuración de exportación
```

Entre los archivos principales están:

- `scripts/managers/game_state.gd`: estado general de la partida.
- `scripts/player/player.gd`: movimiento e interacción del jugador.
- `scripts/levels/level_02_cabin.gd`: puzles de la cabaña e IA del Nutcracker.
- `scripts/levels/level_03_chase.gd`: persecución y mecánica de la cadena.
- `scripts/levels/level_04_summit.gd`: ascenso, descenso y cinemáticas del nivel 4.
- `scripts/levels/santa_combat.gd`: combate final contra Santa y Rudolph.

## Arte, música y recursos

Para crear la identidad del juego combinamos **diseño propio, programación y herramientas de IA como apoyo en la creación de recursos audiovisuales**.

Buscamos mantener un contraste entre la Navidad tradicional y el terror: nieve, luces cálidas, decoración acogedora y música navideña que cambia de carácter conforme avanza la historia.

La IA utilizada como herramienta durante el desarrollo es diferente de la **IA de enemigos** que funciona dentro del juego.

## SHIFT Game Jam 2026

Desarrollamos **MAKESHIFT CHRISTMAS** para la **SHIFT Game Jam**, organizada por el profesor de la materia **Desarrollo de Videojuegos e Inteligencia Artificial**. Tomamos el concepto de cambio como base de la aventura. Nuestro objetivo fue que *SHIFT* no fuera solo un giro de guion, sino que también se sintiera en la jugabilidad, la ambientación y el desarrollo de la historia.

El proyecto está pensado para jugarse en **Windows** y cuenta con comportamientos de IA que influyen directamente en la experiencia del jugador.

## Equipo de desarrollo

**MAKESHIFT CHRISTMAS** fue desarrollado por:

- **ARGANDOÑA MACOLLUNCO ARACELI**
- **CORDERO RODRIGUEZ ISAAC**
- **HERNANDEZ GALLARDO DANIEL ALONSO**
- **RODRIGUEZ DE NOBREGA DANIEL**

El proyecto es el resultado de nuestro trabajo en equipo en diseño, programación, creación de recursos e integración de mecánicas para la **SHIFT Game Jam 2026**.

## Errores y sugerencias

Si encuentras algún error o tienes una sugerencia, puedes abrir un **[Issue](https://github.com/D0CTT/GameJamShift/issues)** en este repositorio.

---

<p align="center">
  <strong>MAKESHIFT CHRISTMAS</strong><br>
  Desarrollado por nuestro equipo para la SHIFT Game Jam 2026, organizada en la materia Desarrollo de Videojuegos e Inteligencia Artificial.<br>
  <a href="https://github.com/D0CTT/GameJamShift">D0CTT/GameJamShift</a>
</p>
