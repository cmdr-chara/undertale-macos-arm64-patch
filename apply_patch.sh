#!/bin/bash
# apply_patch.sh — patch Undertale (Steam, 2015 x86_64 build) per macOS Apple Silicon
# Uso: ./apply_patch.sh [--no-audio-neuter] [--app /path/UNDERTALE.app]
set -e

AUDIO_NEUTER=1
APP=""
while [ $# -gt 0 ]; do
  case "$1" in
    --no-audio-neuter) AUDIO_NEUTER=0; shift;;
    --app) APP="$2"; shift 2;;
    *) echo "opzione sconosciuta: $1"; exit 1;;
  esac
done

if [ -z "$APP" ]; then
  APP="$HOME/Library/Application Support/Steam/steamapps/common/Undertale/UNDERTALE.app"
fi
if [ ! -d "$APP" ]; then
  echo "UNDERTALE.app non trovato in: $APP"
  echo "installa il gioco da Steam o passa --app /path/UNDERTALE.app"
  exit 1
fi

MACOS="$APP/Contents/MacOS"
FRAMEWORKS="$APP/Contents/Frameworks"
RES="$APP/Contents/Resources"
RUNNER="$MACOS/Mac_Runner"
HERE="$(cd "$(dirname "$0")" && pwd)"

echo "== patching: $APP"

# --- 0. backup una tantum ---
if [ ! -f "$RUNNER.orig" ]; then
  cp "$RUNNER" "$RUNNER.orig"
  echo "backup: Mac_Runner.orig"
fi
if [ -f "$RES/game.ios" ] && [ ! -f "$RES/game.ios.orig" ]; then
  cp "$RES/game.ios" "$RES/game.ios.orig"
  echo "backup: game.ios.orig"
fi

# --- 1. lipo thin a x86_64 ---
if lipo -info "$RUNNER" | grep -q 'Non-fat'; then
  echo "1/6 binario già thin x86_64 — skip"
else
  cp "$RUNNER" /tmp/mr_fat_backup.$$
  lipo -thin x86_64 /tmp/mr_fat_backup.$$ -output "$RUNNER" 2>/dev/null || lipo "$RUNNER" -thin x86_64 -output /tmp/mr_thin.$$ && mv /tmp/mr_thin.$$ "$RUNNER"
  echo "1/6 binario assottigliato a x86_64"
fi

# --- 2. compila e installa libglfix.dylib ---
mkdir -p "$FRAMEWORKS"
clang -arch x86_64 -shared -o "$FRAMEWORKS/libglfix.dylib" "$HERE/src/libglfix.m" \
  -framework Cocoa -framework OpenGL -fobjc-arc 2>/dev/null || \
clang -arch x86_64 -shared -o "$FRAMEWORKS/libglfix.dylib" "$HERE/src/libglfix.m" \
  -framework Cocoa -framework OpenGL
install_name_tool -id "@executable_path/../Frameworks/libglfix.dylib" "$FRAMEWORKS/libglfix.dylib"
echo "2/6 libglfix.dylib compilato"

# --- 3. wrapper launcher con DYLD_INSERT_LIBRARIES ---
if [ ! -f "$MACOS/Mac_Runner.bin" ]; then
  mv "$RUNNER" "$MACOS/Mac_Runner.bin"
  cat > /tmp/utlauncher.c <<'EOF'
#include <unistd.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <libgen.h>
int main(int argc, char** argv) {
    char path[4096];
    strncpy(path, argv[0], sizeof(path)-1);
    path[sizeof(path)-1] = 0;
    char* dir = dirname(path);
    char real[4096];
    snprintf(real, sizeof(real), "%s/Mac_Runner.bin", dir);
    char shim[4096];
    snprintf(shim, sizeof(shim), "%s/../Frameworks/libglfix.dylib", dir);
    setenv("DYLD_INSERT_LIBRARIES", shim, 1);
    // ripristina Mac_Runner come argv[0] per il runner
    argv[0] = real;
    execv(real, argv);
    perror("execv");
    return 1;
}
EOF
  clang -arch x86_64 -O2 -o "$RUNNER" /tmp/utlauncher.c
  echo "3/6 wrapper launcher installato (DYLD_INSERT_LIBRARIES)"
else
  echo "3/6 wrapper già presente — skip"
fi

# --- 4. steam_appid.txt ---
echo -n "391540" > "$MACOS/steam_appid.txt"
echo "4/6 steam_appid.txt scritto"

# --- 5. neutralizza audio (opzionale, richiede UndertaleModCli) ---
if [ "$AUDIO_NEUTER" = "1" ]; then
  UTMT_CLI="$(command -v UndertaleModCli || echo "$HERE/utmt/UndertaleModCli")"
  if [ -x "$UTMT_CLI" ] || command -v UndertaleModCli >/dev/null; then
    cp "$RES/game.ios" /tmp/game_patchwork.ios
    (cd /tmp && "$UTMT_CLI" load /tmp/game_patchwork.ios -s "$HERE/utmt/neuter_audio.csx" -o /tmp/game_neutered.ios -f) && \
      cp /tmp/game_neutered.ios "$RES/game.ios" && echo "5/6 audio neutralizzato via UTMT" || \
      echo "5/6 ATTENZIONE: neuter audio fallito — se non hai un dispositivo audio il gioco si congelerà"
  else
    echo "5/6 UndertaleModCli non trovato — skip neuter audio (installalo o usa --no-audio-neuter se hai audio)"
  fi
else
  echo "5/6 neuter audio saltato (--no-audio-neuter)"
fi

# --- 6. codesign adhoc + app nap ---
codesign --force --deep --sign - "$APP" 2>/dev/null && echo "6/6 ri-firmato adhoc"
defaults write com.tobyfox.undertale NSAppSleepDisabled -bool YES 2>/dev/null

echo ""
echo "Fatto. Prima di giocare:"
echo "  1. Steam → proprietà Undertale → disattiva 'Enable the Steam Overlay while in-game'"
echo "  2. avvia da Steam normalmente"
echo "  3. se il boot fallisce (nessuna finestra in ~10s), rilancia: ~1 boot su 5 muore nei primi secondi"
