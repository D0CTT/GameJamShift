# MAKE/SHIFT CHRISTMAS — Nivel 2: La cabaña (edición visual)

**Actualización del 5 de diciembre de 2026.** Esta revisión separa la geometría del nivel de su lógica: la cabaña ya **NO** se genera completamente por código. Las escenas aparecen en el editor 3D de Godot antes de ejecutar el juego y pueden modificarse individualmente.

## Abrir el proyecto sin sobrescribir tu versión anterior

1. Descomprime `GameJamShift_Nivel_2_Editable_v4.zip` en una carpeta nueva.
2. En Godot 4.7.2, importa el `project.godot` de esa carpeta.
3. Espera a que termine la importación inicial de los archivos `.glb`.
4. Abre `tests/test_level_02.tscn` y pulsa **F6** para probar el recorrido.
5. Para editar los objetos del escenario, abre directamente las escenas que aparecen a continuación. Están guardadas en `res://scenes/art/level_02/`.

## Escenas 100 % visibles y editables en Godot

| Escena | Qué puedes editar desde el editor 3D |
|---|---|
| `cabin_environment.tscn` | Composición general de todos los grupos del nivel. |
| `cabin_forest.tscn` | Árboles, rocas, suelo, nieve y colisiones que cierran el mapa. |
| `cabin_shell.tscn` | Paredes, tejado, puertas, ventanas, lámparas y corona colocada. |
| `cabin_entrance.tscn` | Llave y corona del felpudo; punto interactivo invisible para colgarla. |
| `cabin_indoor_tree.tscn` | Árbol navideño, bombillas, cables de luces, punto de colocación. |
| `cabin_main_room.tscn` | Chimenea, muebles, tres calcetines recogibles, ganchos y calcetines colgados. |
| `cabin_evidence_room.tscn` | Tres elfos tumbados boca arriba, charcos planos de sangre y luz de la habitación. |
| `cabin_descent_props.tscn` | Leche y galletas, con objetos destructibles durante el regreso. |

La escena principal sigue siendo `res://scenes/levels/level_02_cabin.tscn`, que instancia `CabinArt` desde `cabin_environment.tscn`. Si quieres editar los hijos desde esa escena, utiliza **Editable Children** (Hijos editables) sobre la instancia `CabinArt`, o abre directamente el subescenario correspondiente (recomendado).

Para editar modelos que están ocultos durante el ascenso, activa temporalmente el icono del **ojo** junto a `PlacedBulbs` (luces del árbol), `StockingTarget0/1/2` (calcetines ya colgados) o `KeyPickup` (llave). Luego vuelve a dejar esos nodos ocultos, porque se muestran durante el juego cuando corresponda.

El archivo `scripts/levels/level_02_art.gd` solo conecta referencias y controla la aparición de elementos; **ya no dibuja los modelos ni genera toda la geometría al ejecutar**.

## Recorrido del ascenso

1. Recoge la **corona** (`E`) para revelar la **llave** oculta.
2. Coloca la corona en la puerta (no se ve ningún bloque amarillo de interacción).
3. Recoge la llave y utilízala para abrir la puerta principal.
4. Dentro, coloca las luces procedentes del nivel 1 sobre el **árbol interior**. Se encienden las luces y se ilumina la cabaña.
5. Encuentra los **tres calcetines** y cuélgalos individualmente en los ganchos pequeños junto a la chimenea. Se abre la puerta a la habitación trasera.
6. Accede a la habitación de los cadáveres: el descubrimiento se registra al entrar, o puedes examinar el lugar con `E`.
7. Solo después de descubrir los cuerpos, interactúa (`E`) con la **puerta trasera** para pasar al nivel 3.

## Cómo se han corregido los elementos visuales

- **Cadáveres:** se reutiliza `res://scenes/art/characters/fallen_elf.tscn`; la orientación del cuerpo apunta el rostro hacia arriba. La sangre usa pequeños charcos y gotas planos, pegados al suelo; no hay manchas verticales.
- **Bosque:** se instancian los pinos y las rocas originales del nivel 1, con mayor densidad alrededor de la cabaña. Existen colisiones invisibles a los lados, delante y detrás, para que el jugador no rodee el edificio ni caiga del mapa. Son nodos `Invisible*Barrier` editables dentro de `cabin_forest.tscn`.
- **Corona:** se coloca el `.glb` real en la puerta; se ha eliminado la caja amarilla grande del punto de interacción. Las luces exteriores son apliques más pequeños y discretos.
- **Calcetines:** se usan los `.glb` aportados, con escala reducida, colocación vertical y ganchos pequeños. No se crean modelos nuevos al interactuar; se activan los modelos que ya están en `cabin_main_room.tscn`.
- **Luces del árbol:** las bombillas y sus cables están colocados en anillos alrededor del árbol interior. Están dentro de `cabin_indoor_tree.tscn`, bajo `Visual/PlacedBulbs` y permanecen ocultos hasta poner las luces.
- **Iluminación:** la lámpara de la sala principal y la de los cadáveres se activan al decorar el árbol; sus nodos y posiciones se pueden ajustar manualmente.

## Descenso y controles

- Durante el regreso, los siete objetivos destructibles se resaltan en rojo: leche, galletas, tres calcetines, puerta principal y árbol interior.
- En el test `tests/test_level_02.tscn`, la tecla **B** inicia el descenso de prueba.
- Movimiento: **WASD**; mirar: **ratón**; interactuar: **E**; soltar: **Q**; correr: **Shift**; saltar: **Espacio**; golpear durante el descenso: **clic izquierdo**.

## Sobre las pruebas

Se han comprobado estáticamente las rutas de recursos, los enlaces entre escenas y los identificadores de objetos. **No se ha podido ejecutar Godot en el entorno de creación**, así que la carga y el comportamiento final deben comprobarse en el editor local. Prueba la escena con F6 y revisa `Debugger > Errors` antes de integrar los cambios en GitHub.
