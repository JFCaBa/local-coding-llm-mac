Esta carpeta es un paquete Swift (`TetrisEngine`). Escribe en `Sources/TetrisEngine/Tetris.swift` un motor de Tetris sin interfaz (sin dependencias) con la clase pública `Tetris`.

`public init(width: Int = 10, height: Int = 20, next: (() -> String)? = nil)`: `next()` devuelve la letra de la siguiente pieza ("I","O","T","S","Z","J","L"); si es nil, se elige al azar. El inicializador hace aparecer la primera pieza.

Piezas, en su matriz inicial (filas de arriba abajo, # = ocupada):
I: `....` `####` `....` `....`   O: `##` `##`   T: `.#.` `###` `...`   S: `.##` `##.` `...`
Z: `##.` `.##` `...`   J: `#..` `###` `...`   L: `..#` `###` `...`

Una pieza aparece con la esquina superior izquierda de su matriz en la fila 0 y la columna floor((width - tamaño de la matriz) / 2).

Propiedades públicas (de solo lectura desde fuera):
- `grid: [[String?]]`: [fila][columna] solo con las piezas ya fijadas: `nil` o la letra. La fila 0 es la de arriba.
- `current: String`: letra de la pieza activa. `score: Int`, `lines: Int`: empiezan en 0. `gameOver: Bool`.

Métodos públicos (márcalos con `@discardableResult`):
- `cells() -> [[Int]]`: las 4 posiciones [fila, columna] de la pieza activa, en cualquier orden.
- `left() -> Bool`, `right() -> Bool`: mueven una columna. Devuelven true si se movió; si no cabe, false y nada cambia.
- `rotate() -> Bool`: gira la matriz 90 grados en sentido horario. Si no cabe, prueba a desplazarla, en este orden, -1, +1, -2 y +2 columnas. Si nada cabe, devuelve false y nada cambia. Si gira, true.
- `down() -> Bool`: baja una fila y devuelve true. Si no puede bajar, fija la pieza, elimina las filas completas, suma la puntuación, hace aparecer la siguiente y devuelve false.
- `drop() -> Int`: baja la pieza hasta el fondo y la fija como `down()`. Devuelve el número de filas que ha bajado.

Puntuación por eliminar 1, 2, 3 o 4 filas a la vez: 100, 300, 500, 800. `lines` acumula las filas eliminadas.
Si la pieza nueva choca al aparecer, `gameOver` pasa a true. Desde entonces los métodos de movimiento no cambian nada: `left`, `right`, `rotate` y `down` devuelven false y `drop` devuelve 0.

Escribe también pruebas en `Tests/TetrisEngineTests/TetrisTests.swift` (XCTest) y comprueba que pasan con `swift test --disable-sandbox`.
