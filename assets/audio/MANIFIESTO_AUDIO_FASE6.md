# Manifiesto de audio — Fase 6

Audio **100 % original**, producido por síntesis local (Python + numpy/scipy) y codificado
con ffmpeg/libvorbis. Sin samples, sin bancos de sonido, sin material con copyright:
cada nota, golpe y ambiente se genera desde cero en el script de síntesis.
Estilo: dark/grimdark de frontera minera (Re menor/frigio, laúd oscuro, cuerdas graves,
coro, trompas, campanas inarmónicas, tambores de marco y de guerra, sonajero de huesos,
pico/yunque como firma minera), en línea con `docs/05-direccion-artistica.md`
(luz cálida de antorcha contra sombras frías; UI de madera oscura, pergamino y latón)
y con el contrato de `src/audio/README.md` (buses Music/SFX/UI, crossfade por contexto).

**Total: 36 archivos `.ogg` Vorbis, 44 100 Hz, ~7.7 MB.**
Música y ambientes en estéreo; SFX en mono (aptos para posicionamiento 2D en Godot).

## Método

- **Instrumentos sintetizados**: laúd/arpa (armonicos aditivos con decaimiento por parcial
  e inarmonicidad leve de cuerda + ruido de púa), cuerda frotada grave (vibrato tardío),
  coro oscuro (formantes fijos + desafinación lenta), trompa, campana (parciales
  inarmónicos 0.5/1/2.02/2.74/3.76/5.43), flauta de aliento, tambor (seno con caída de
  tono + piel ruidosa), tom, sonajero de huesos, pico/yunque metálico, dron.
  SFX con whooshes de ruido filtrado por STFT, gruñidos/rugidos FM con AM, chirrido de
  bisagra FM, papel/tela/excavación con ruido filtrado.
- **Reverb**: convolución FFT con respuesta impulsiva estéreo generada (ruido con
  decaimiento exponencial, paso bajo), mezcla húmeda 0.16–0.34 según tema.
- **Loops sin click (música)**: cada tema es un número entero de compases y la progresión
  regresa a la tónica; se renderiza con 5 s de cola extra y esa cola (decaimientos +
  reverb) se **pliega sobre el inicio** del archivo, de modo que al repetir no se corta
  ninguna cola ni hay salto de sample. Cada nota lleva fade-in de 2 ms.
- **Loops sin click (ambientes)**: cama continua con crossfade circular de 3 s;
  eventos (búho, ranas, campanas…) con la misma cola plegada.
- **Niveles**: compresión suave (tanh) y normalización por peak: música ≈ −1.5 dBFS,
  ambientes ≈ −6 dBFS, SFX −1.4…−3.6 dBFS (UI más bajo a propósito: hover −12.1,
  click/back −6.0). Sin clipping (0 muestras ≥ 0.999 en los 36 archivos).
- **Codificación**: OGG Vorbis — música q6, ambientes q5, SFX q6 mono.

## Música (7 temas loopables)

| Archivo | Dur. (s) | Canales | Peak (dBFS) | RMS (dBFS) | Descripción |
|---|---|---|---|---|---|
| `musica_menu.ogg` | 53.33 | 2 | -1.13 | -14.27 | Menú. 72 BPM, 16 compases, Re menor (Dm–Bb–Gm–A). Laúd arpegiado, dron, campana grave, melodía pulsada; coro desde el compás 9. |
| `musica_exploracion_construccion.ogg` | 45.71 | 2 | -1.40 | -13.58 | Exploración/construcción. 84 BPM, 16 compases, Re dórico. Laúd, flauta de aliento, tambor de marco, sonajero de huesos y golpe de pico lejano cada 4 compases. |
| `musica_combate_oleada.ogg` | 43.64 | 2 | -1.37 | -11.46 | Combate/oleada. 132 BPM, 24 compases, Re frigio (Dm–Eb). Ostinato de cuerdas graves, tambores de guerra, trompas, coro a golpes en cada frase. |
| `musica_mazmorra.ogg` | 48.00 | 2 | -1.46 | -13.96 | Mazmorra. 60 BPM, 12 compases. Dron Dm/Eb con segunda menor sostenida, gotas-campana de cristal, flauta fragmentada, piedra que raspa, pulso grave. |
| `musica_jefe.ogg` | 40.00 | 2 | -1.34 | -11.75 | Jefe. 144 BPM, 24 compases, Re frigio dominante (Dm–Eb–A). Tambores sincopados, coro cantado a golpes, campana de duelo cada 4 compases, trompas. |
| `musica_victoria.ogg` | 36.00 | 2 | -1.28 | -12.93 | Victoria. 80 BPM, 12 compases, Re mayor con Bb prestado (dorado pero oscuro). Trompas, campanas, coro, marcha ligera. |
| `musica_derrota.ogg` | 42.86 | 2 | -1.47 | -12.10 | Derrota. 56 BPM, 10 compases, Re menor. Lamento de cuerda frotada descendente, laúd ralo, coro, campana. |

## Ambientes (4 loops de 32 s)

| Archivo | Dur. (s) | Canales | Peak (dBFS) | RMS (dBFS) | Descripción |
|---|---|---|---|---|---|
| `ambiente_bosque.ogg` | 32.00 | 2 | -6.35 | -25.07 | Bosque nocturno: hojas y viento filtrados, pájaros lejanos escasos, búho (2 ululatos), ramitas. |
| `ambiente_agua.ogg` | 32.00 | 2 | -6.21 | -22.81 | Río: corriente filtrada con oleaje lento, gorgoteo/burbujas, salpicaduras suaves. |
| `ambiente_pantano.ogg` | 32.00 | 2 | -5.71 | -24.25 | Pantano: fondo grave turbio, ranas, trino de insectos, burbujas de lodo, juncos. |
| `ambiente_viento_oscuro.ogg` | 32.00 | 2 | -6.19 | -24.46 | Viento oscuro de altura/mina: ráfagas, rumor grave, silbido entre rocas, campana lejana, gravilla. |

## Efectos (25 SFX mono)

| Archivo | Dur. (s) | Canales | Peak (dBFS) | RMS (dBFS) | Descripción |
|---|---|---|---|---|---|
| `sfx_ui_hover.ogg` | 0.16 | 1 | -12.11 | -22.26 | UI hover: toque suave de laúd/madera (muy bajo a propósito). |
| `sfx_ui_click.ogg` | 0.24 | 1 | -6.07 | -17.75 | UI click: piedra/latón + nota pulsada. |
| `sfx_ui_back.ogg` | 0.50 | 1 | -5.99 | -17.65 | UI atrás: dos notas pulsadas descendentes. |
| `sfx_construir.ogg` | 0.80 | 1 | -1.95 | -14.77 | Tres martillazos de madera/piedra + yunque. |
| `sfx_completar_edificio.ogg` | 1.80 | 1 | -2.05 | -17.15 | Martillazo final + arpegio mayor, campana y coro breve. |
| `sfx_recolectar.ogg` | 0.72 | 1 | -2.76 | -16.28 | Arpegio ascendente + tintineo metálico + roce de hojas. |
| `sfx_revelar.ogg` | 0.99 | 1 | -1.94 | -15.18 | Excavar tierra, golpe grave, placa de piedra (yunque) y nota de revelado. |
| `sfx_bandera.ogg` | 0.62 | 1 | -3.13 | -17.69 | Aleteo de tela + golpe de asta + nota corta. |
| `sfx_emboscada.ogg` | 0.85 | 1 | -1.47 | -13.89 | Tambor súbito, acorde disonante de cuerdas (D/Eb), chillido descendente, sonajero. |
| `sfx_ataque_cuerpo.ogg` | 0.60 | 1 | -2.29 | -18.00 | Whoosh de arma + impacto con filo metálico. |
| `sfx_ataque_arco.ogg` | 0.57 | 1 | -3.07 | -18.06 | Cuerda de arco (twang) + silbido de flecha. |
| `sfx_ataque_magia.ogg` | 1.03 | 1 | -2.67 | -17.17 | Whoosh ascendente + campanitas de cristal + glissando. |
| `sfx_impacto.ogg` | 0.48 | 1 | -1.80 | -20.10 | Golpe grave con crujido y anillo metálico. |
| `sfx_muerte_unidad.ogg` | 1.39 | 1 | -2.51 | -15.97 | Lamento de cuerda descendente, aliento y tambor suave. |
| `sfx_muerte_enemigo.ogg` | 0.99 | 1 | -2.09 | -17.37 | Gruñido gutural descendente, caída y huesos. |
| `sfx_carta.ogg` | 0.85 | 1 | -4.28 | -18.07 | Deslizamiento de papel/pergamino + brillo pulsado. |
| `sfx_reliquia.ogg` | 2.04 | 1 | -2.47 | -17.63 | Campana, coro menor y arpegio de cristal. |
| `sfx_nivel.ogg` | 1.59 | 1 | -2.08 | -16.86 | Llamada de trompa en dos notas + campana (subida de nivel). |
| `sfx_aviso_oleada.ogg` | 2.29 | 1 | -1.53 | -12.39 | Cuerno de guerra largo + campana + redoble de tambores. |
| `sfx_jefe.ogg` | 2.60 | 1 | -1.51 | -17.24 | Rugido grave, tambor enorme, campana de duelo y coro disonante. |
| `sfx_criatura.ogg` | 0.79 | 1 | -2.91 | -13.21 | Llamada de criatura en dos sílabas (FM) sobre gruñido leve. |
| `sfx_trampa.ogg` | 0.64 | 1 | -2.14 | -17.13 | Click de mecanismo, chasquido metálico, whoosh de púas y golpe. |
| `sfx_cofre.ogg` | 1.69 | 1 | -2.39 | -17.68 | Bisagra que chirría, tapa, monedas metálicas y brillo. |
| `sfx_victoria_sting.ogg` | 2.19 | 1 | -2.00 | -16.37 | Sting corto de victoria (trompas D–F#–A); no duplica el tema largo. |
| `sfx_derrota_sting.ogg` | 2.59 | 1 | -2.45 | -15.19 | Sting corto de derrota (cuerda descendente + campana); no duplica el tema largo. |

## Verificación (ffprobe/ffmpeg + decodificación completa)

- Los 36 archivos decodifican sin error; codec Vorbis, 44 100 Hz
  (música/ambientes estéreo, SFX mono). Duraciones y niveles de las tablas medidos
  sobre el OGG ya codificado, no sobre el WAV previo.
- **Sin clipping**: 0 muestras ≥ 0.999 en ningún archivo; peak máximo global −1.13 dBFS.
- **Sin silencio roto**: silencio inicial ≤ 0.003 s en todo; colas de silencio en SFX
  ≤ 0.06 s (recorte a −54 dB + 40 ms); música/ambientes sin silencio en cabeza ni cola.
- **Loops**: salto de sample último→primero entre 0.0017 y 0.043 (música/ambientes),
  siempre muy por debajo del salto interno típico (percentil 99.9: 0.06–0.26),
  es decir, la unión del loop es más suave que los ataques internos normales.
  Los temas tranquilos (menú, victoria, derrota) regresan con acento de compás
  (campana/tambor en el tiempo 1): es un acento musical, no un click.
- Contraste con `ffmpeg volumedetect` en 4 archivos: mean/max coinciden con la
  medición propia (p. ej. `musica_menu`: mean −14.3 dB, max −1.1 dB).
- RMS de música −11.5…−14.3 dBFS: es nivel de archivo, pensado para que el bus Music
  trabaje con ganancia negativa (sugerido −6 dB de partida) y deje sitio a SFX/UI.
  Ambientes RMS −22.8…−25.1 dBFS, para mezclar bajo la música sin taparla.

## Limitaciones honestas

- Es síntesis aditiva/FM, no instrumentos grabados: laúd, coro y cuerdas son
  evocaciones creíbles en mezcla de juego, no realismo orquestal. El coro no pronuncia
  sílabas; las «voces» de criatura/jefe son FM, no grabaciones animales.
- No se ha escuchado dentro de Godot ni se ha integrado con `AudioDirector`:
  la verificación es de archivo (duración, canales, niveles, loops, silencio).
  Falta la escucha en contexto (mezcla con gameplay, crossfades entre temas,
  loop activado en el import de Godot) antes de darlo por cerrado.
- En Godot hay que activar **Loop** en el import de `musica_*` y `ambiente_*`
  (Vorbis no guarda el flag de loop del motor). Los SFX no deben loopear.
- Una sola variante por SFX: ataques/impactos repetidos muy seguidos pueden sonar
  idénticos; si molesta en juego, la solución es variación de pitch en el
  `AudioDirector` (±3–5 %) o variantes futuras, no está resuelto en los archivos.
- Los temas son loops de 36–53 s con variación interna limitada (segunda mitad con
  coro/capa extra); no hay capas adaptativas (stems) para intensidad variable.
