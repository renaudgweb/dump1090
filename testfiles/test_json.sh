#!/bin/bash
# Check position, squawk, vert_rate and seen in /data.json, SBS output, and openaip.txt. Usage: make && testfiles/test_json.sh
cd "$(dirname "$0")/.." || exit 1
./dump1090 --net-only --net-http-port 18080 --net-ro-port 18002 \
    --net-ri-port 18001 --net-sbs-port 18003 >/dev/null 2>&1 &
trap 'kill $!' EXIT
sleep 1

send() { printf '*%s;\n' "$@" > /dev/tcp/127.0.0.1/18001; sleep 0.5; }
check() {
    local json; json=$(curl -s http://127.0.0.1:18080/data.json)
    [[ $json == *"$1"* ]] || { echo "FAIL: expected $1 in: $json"; exit 1; }
}

check_sbs() {
    local line; read -r -t 2 line <&3
    [[ $line == "$1" ]] || { echo "FAIL: expected $1 in SBS: $line"; exit 1; }
}

check '['   # Aircraft are only tracked after the first HTTP request.
send 8d4d2023587580b7f39a3ed2e81e   # First half of the position.
check '"lat":null, "lon":null'
check '"seen":'
send 8d4d20235875744e5986a6088193   # Second half.
check '"lat":37.'
check '"squawk":null, "vert_rate":null'
send 280010248c796b                 # DF5, leading zero in the squawk.
check '"squawk":"0112"'
send 8d4d2023991094ad487c14fc9e3d   # Descending.
check '"vert_rate":-1920'
send 8d4d2023991094ad407c14923c35   # Climbing.
check '"vert_rate":1920'
send 8d4d2023991094ad48001416d026   # Not available.
check '"vert_rate":null'
send 8d4d20239b1094ad487c14bb9fda   # Airspeed subtype (3).
check '"vert_rate":-1920'

exec 3<>/dev/tcp/127.0.0.1/18003; sleep 0.5
send 8d4d2023991094ad487c14fc9e3d   # Descending.
check_sbs 'MSG,4,,,4D2023,,,,,,,,391,157,,,-1920,,0,0,0,0'
send 8d4d2023991094ad48001416d026   # Not available: empty field.
check_sbs 'MSG,4,,,4D2023,,,,,,,,391,157,,,,,0,0,0,0'

# The openAIP key must not be readable by other web sites (no CORS header).
headers=$(curl -s -o /dev/null -D - http://127.0.0.1:18080/openaip.txt)
[[ $headers == *text/plain* && $headers != *Access-Control* ]] ||
    { echo "FAIL: openaip.txt headers: $headers"; exit 1; }
echo OK
