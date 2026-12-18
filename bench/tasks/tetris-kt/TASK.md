Crea en esta carpeta `src/Tetris.kt`, un motor de Tetris sin interfaz en Kotlin (sin dependencias, paquete por defecto) con la clase `Tetris`.

`Tetris(width: Int = 10, height: Int = 20, next: (() -> String)? = null)`: `next()` devuelve la letra de la siguiente pieza ("I","O","T","S","Z","J","L"); si es null, se elige al azar. El constructor hace aparecer la primera pieza.

Piezas, en su matriz inicial (filas de arriba abajo, # = ocupada):
I: `....` `####` `....` `....`   O: `##` `##`   T: `.#.` `###` `...`   S: `.##` `##.` `...`
Z: `##.` `.##` `...`   J: `#..` `###` `...`   L: `..#` `###` `...`

Una pieza aparece con la esquina superior izquierda de su matriz en la fila 0 y la columna floor((width - tamaño de la matriz) / 2).

Propiedades (de solo lectura desde fuera):
- `grid: List<List<String?>>`: [fila][columna] solo con las piezas ya fijadas: `null` o la letra. La fila 0 es la de arriba.
- `current: String`: letra de la pieza activa. `score: Int`, `lines: Int`: empiezan en 0. `gameOver: Boolean`.

Métodos:
- `cells(): List<Pair<Int, Int>>`: las 4 posiciones (fila, columna) de la pieza activa, en cualquier orden.
- `left(): Boolean`, `right(): Boolean`: mueven una columna. Devuelven true si se movió; si no cabe, false y nada cambia.
- `rotate(): Boolean`: gira la matriz 90 grados en sentido horario. Si no cabe, prueba a desplazarla, en este orden, -1, +1, -2 y +2 columnas. Si nada cabe, devuelve false y nada cambia. Si gira, true.
- `down(): Boolean`: baja una fila y devuelve true. Si no puede bajar, fija la pieza, elimina las filas completas, suma la puntuación, hace aparecer la siguiente y devuelve false.
- `drop(): Int`: baja la pieza hasta el fondo y la fija como `down()`. Devuelve el número de filas que ha bajado.

Puntuación por eliminar 1, 2, 3 o 4 filas a la vez: 100, 300, 500, 800. `lines` acumula las filas eliminadas.
Si la pieza nueva choca al aparecer, `gameOver` pasa a true. Desde entonces los métodos de movimiento no cambian nada: `left`, `right`, `rotate` y `down` devuelven false y `drop` devuelve 0.

Escribe también `test/TetrisTest.kt` con pruebas (con una función `main()` que use los ayudantes de `test/Harness.kt`) y comprueba que pasan con `./test.sh`.
