Crea en esta carpeta `tetris.js`, un motor de Tetris sin interfaz (CommonJS, sin dependencias) que exporte `{ Tetris }`.

`new Tetris({ width = 10, height = 20, next })`: `next()` devuelve la letra de la siguiente pieza ("I","O","T","S","Z","J","L"); si no se pasa, se elige al azar. El constructor hace aparecer la primera pieza.

Piezas, en su matriz inicial (filas de arriba abajo, # = ocupada):
I: `....` `####` `....` `....`   O: `##` `##`   T: `.#.` `###` `...`   S: `.##` `##.` `...`
Z: `##.` `.##` `...`   J: `#..` `###` `...`   L: `..#` `###` `...`

Una pieza aparece con la esquina superior izquierda de su matriz en la fila 0 y la columna floor((width - tamaño de la matriz) / 2).

Propiedades:
- `grid`: matriz [fila][columna] solo con las piezas ya fijadas: `null` o la letra. La fila 0 es la de arriba.
- `current`: letra de la pieza activa. `score`, `lines`: empiezan en 0. `gameOver`: booleano.

Métodos:
- `cells()`: las 4 posiciones [fila, columna] de la pieza activa, en cualquier orden.
- `left()`, `right()`: mueven una columna. Devuelven true si se movió; si no cabe, false y nada cambia.
- `rotate()`: gira la matriz 90 grados en sentido horario. Si no cabe, prueba a desplazarla, en este orden, -1, +1, -2 y +2 columnas. Si nada cabe, devuelve false y nada cambia. Si gira, true.
- `down()`: baja una fila y devuelve true. Si no puede bajar, fija la pieza, elimina las filas completas, suma la puntuación, hace aparecer la siguiente y devuelve false.
- `drop()`: baja la pieza hasta el fondo y la fija como `down()`. Devuelve el número de filas que ha bajado.

Puntuación por eliminar 1, 2, 3 o 4 filas a la vez: 100, 300, 500, 800. `lines` acumula las filas eliminadas.
Si la pieza nueva choca al aparecer, `gameOver` pasa a true. Desde entonces los métodos de movimiento no cambian nada: `left`, `right`, `rotate` y `down` devuelven false y `drop` devuelve 0.

Escribe también `tetris.test.js` con pruebas (`node --test`) y comprueba que pasan.
