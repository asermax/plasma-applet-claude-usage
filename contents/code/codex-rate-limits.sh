#!/usr/bin/env bash
# Prints the Codex account rate limits as the JSON-RPC response line of the Codex CLI's app server.
# The server exits as soon as its stdin closes, before it answers, so a coprocess keeps stdin open
# until the answer arrives.

coproc server { timeout 30 codex app-server 2>/dev/null; }

printf '%s\n' \
    '{"id":1,"method":"initialize","params":{"clientInfo":{"name":"plasma-applet-claude-usage","version":"1"}}}' \
    '{"method":"initialized"}' \
    '{"id":2,"method":"account/rateLimits/read"}' >&"${server[1]}"

grep -m1 '"id":2' <&"${server[0]}"
status=$?

kill "$server_PID" 2>/dev/null

exit $status
