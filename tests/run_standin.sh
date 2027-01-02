#!/bin/sh
# The real DLL in a stand-in for the Steam game, 5 cases at the same time (about 50 s). From the repo root, after tools/build_dll.py:
#   sh tests/run_standin.sh IMAGE SPRITES
o=work/dll/out; fail=0
gcc -O2 -Wall tests/standin.c -static -lwinmm -Wl,--image-base,0x7FF600000000 -o $o/standin.exe || exit 1
for i in normal late version menu traits; do
  rm -rf "$o/$i"; mkdir -p "$o/$i/Z4DD/overlay"; cp $o/dinput8.dll "$o/$i/"; cp dll/Z4DD.ini "$o/$i/Z4DD/"
  p=10; t=false; [ $i = traits ] && p=1 && t=true
  sed "s/^  PERIOD         = 30,/  PERIOD         = $p,/; s/^  TRAITS         = true,/  TRAITS         = $t,/" lua/z4dd.lua > "$o/$i/Z4DD/z4dd.lua"
  (timeout 90 $o/standin.exe "$o/$i/dinput8.dll" "$1" "$i" $2 > "$o/$i/out.txt" 2>&1; echo $? > "$o/$i/rc") &
done
wait
for i in normal late version menu traits; do echo "== $i"; cat "$o/$i/out.txt"; echo "-- DLL log"; cut -c1-200 "$o/$i/Z4DD/z4dd_dll_log.txt"; [ "$(cat "$o/$i/rc")" = 0 ] || { echo "FAIL $i: $(cat "$o/$i/rc")"; fail=1; }; grep -iE "ERROR" "$o/$i/Z4DD/"*.txt | grep -v "errors 0" && fail=1; done
exit $fail
