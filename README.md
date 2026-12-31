# Mega Man X8 Co-op Mod

Two-player co-op for Mega Man X8 on PS2, running on the PCSX2 emulator. Free, fan-made and open source.
[Português abaixo](#português)

- **Local co-op:** each controller moves one character
- **L2** calls your partner, revives them with half health and frees them from a grab
- **Hold L2** for 1 second to trade characters
- **Two vehicles** in the bike stage and the flying stage, one for each player
- **Ride Armor for two**, and a camera that shows both players on vehicles
- **Infinite Retry Chips**
- **Free camera:** R3 pauses the game and lets you fly around the stage
- **Launcher** in English and Portuguese to turn each mod on and off while you play, with a notice when a new version is out

You need your own copy of the European version (SLES-52988) and PCSX2 (tested on v1.7.5416). The game is not included. Not every stage has been tested yet.

**To install,** download the .zip from the Releases page and follow `HOW TO INSTALL - COMO INSTALAR.txt`.

## Is it safe?

The launcher is written in Python and all of its code is in this repository. It:

- reads and writes the memory of a running PCSX2 (`bridge/procmem.py`), to flip the mod switches
- writes one cheat file, `SLES-52988_AA3F4F82.pnach`, in PCSX2's cheats folder, and keeps a copy of any other file it finds there with that name
- creates `config.json` and a `mods` folder next to itself, and temporary files while it is open
- when it opens, asks GitHub for the number of the latest version (`launcher/update.py`). It sends nothing about you
- if there is a new version, shows a notice. Only when you click it, the launcher downloads that release from this project, checks its SHA-256 and replaces its own .exe

Antivirus programs may still flag it: the .exe is not digitally signed, it is packed with PyInstaller, and it touches another program's memory. If you prefer, build it yourself.

SHA-256 of the released `Mega-Man X8 Mod Manager.exe`:

    97924b92ef09d4f8274eec7cf3a9e2a30d52d2082ef5bdf3fcea0b04bcae8151

## Build it yourself

On Windows, with Python 3.11 or newer, in PowerShell:

    python -m venv local\venv
    local\venv\Scripts\python -m pip install -r requirements-build.txt
    powershell -ExecutionPolicy Bypass -File tools\build_exe.ps1

Your .exe will not have the same SHA-256, because PyInstaller's output changes with each build. To run without building: `python launcher\launcher.pyw`.

## Folders

| Folder | What it is |
|---|---|
| `launcher` | the window, and `modkit.py`, which turns the mods into a cheat file |
| `mods` | the mods, one text file each |
| `mod` | the finished cheat file, to use without the launcher |
| `bridge` | access to PCSX2's memory |
| `tools` | build script and research tools |
| `NOTES.md` | what we found inside the game, and what was tested |

## Português

Co-op para dois jogadores no Mega Man X8 de PS2, no emulador PCSX2. Gratuito, feito por fã e de código aberto.

**Para instalar,** baixe o .zip na página Releases e siga o `HOW TO INSTALL - COMO INSTALAR.txt`. Você precisa da sua própria cópia da versão europeia (SLES-52988).

**É seguro?** Todo o código do launcher está aqui. Ele lê e altera a memória do PCSX2 aberto, grava um arquivo de cheats na pasta do PCSX2 e cria um `config.json` e a pasta `mods` ao lado dele. Ao abrir, ele só pergunta ao GitHub qual é a versão mais nova. Não envia nada sobre você. Se houver versão nova, mostra um aviso; só quando você clica, ele baixa a versão deste projeto, confere o SHA-256 e troca o próprio .exe. O antivírus ainda pode reclamar, porque o .exe não tem assinatura digital e mexe na memória de outro programa. Se preferir, gere o seu próprio .exe com os comandos acima.

## License and credits

The code is under the MIT license (`LICENSE`). The license does **not** cover the artwork in `launcher/assets`, nor the Mega Man X8 name and characters: those belong to Capcom. This project is not affiliated with Capcom.

Made with the help of Claude (AI) and the [coop-anything](https://github.com/cranebeaker/coop-anything) playbook.
