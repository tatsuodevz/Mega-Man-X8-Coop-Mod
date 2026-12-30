# Packs the launcher into one .exe. Needs a venv with: pip install pyinstaller==6.22.3
param([string]$python="$PSScriptRoot\..\local\venv\Scripts\python.exe")
$root=(Resolve-Path "$PSScriptRoot\..").Path; $work="$root\local\build"
& $python -m PyInstaller --noconfirm --clean --log-level ERROR --onefile --windowed --name 'Mega-Man X8 Mod Manager' `
  --icon "$root\launcher\assets\icon.ico" --paths "$root\launcher" --paths "$root\bridge" `
  --add-data "$root\launcher\assets;assets" --add-data "$root\mods;mods" `
  --distpath $root --workpath $work --specpath $work "$root\launcher\launcher.pyw"
