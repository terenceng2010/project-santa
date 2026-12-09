#!/bin/bash
# Runs the three-process internet-play test headless. Usage: tests/run_online_test.sh /path/to/godot
G=${1:-godot}
cd "$(dirname "$0")/.."
$G --headless --path . res://tests/online_test.tscn -- server --ws-port 8912 --http-port 8913 > /tmp/online_server.log 2>&1 &
S=$!
sleep 2
$G --headless --path . res://tests/online_test.tscn -- alice --ws-port 8912 --fake-lag 150 > /tmp/online_alice.log 2>&1 &
A=$!
$G --headless --path . res://tests/online_test.tscn -- bob --ws-port 8912 > /tmp/online_bob.log 2>&1 &
B=$!
wait $A $B $S
grep -hE "PASS|FAIL|DONE|hits with|SCRIPT ERROR" /tmp/online_server.log /tmp/online_alice.log /tmp/online_bob.log
