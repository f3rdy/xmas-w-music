# xmas-w-music

A blinking Christmas tree and 30 seconds of chiptune in **1021 bytes**.
x86-64 Linux ELF, no libc, no linker, no audio file.

![The NFO file](screenshot.png)

## Run

```
fasm xmas-w-music.asm xmas-w-music
chmod +x xmas-w-music
./xmas-w-music
```

Needs [flat assembler](https://flatassembler.net/) to build and `aplay` (alsa-utils) for the sound.
Without `aplay` the tree blinks silently.

## How it works

- The whole song is synthesized into a memfd at startup: square wave lead with
  a bell-like decay, a bass that hops an octave, noise bells and an echo.
- A child process plays it with `aplay`, the parent draws the tree in time.
- The motif has four notes, the tree has four kinds of ornaments. Each note
  lights up its own kind, the star marks the downbeat.
- The score takes 92 bytes: 10 patterns of 6 steps and 32 bars of one byte.

## Credits

- Original tree (571 bytes, silent): Víctor Duarte Melo
- Tune: "Shchedryk", known as "Carol of the Bells", by Mykola Leontovych.
  The notes were transcribed from the score in the
  [Wikipedia article](https://en.wikipedia.org/wiki/Shchedryk_(song)).

## License

[MIT](LICENSE). The original tree is by Víctor Duarte Melo, published here with his permission.
