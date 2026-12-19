# Trivia

- The addon does not know whether the game lets it change the page in combat.
  It tries, and listens for the game's refusal. Only then does it start holding
  pages until a fight ends (`719e2a3`).
- The game sends the "your form changed" event every few seconds while nothing
  has changed. Every rule compares against what it last saw, or the bar would
  snap back to a page all day (`719e2a3`).
- The tests build Lua 5.1.5 from source, against a pinned checksum, the first
  time they run. That is the Lua the game runs, and a newer one would accept
  code the game rejects (`719e2a3`).
- The stand-in for the game used by the tests answers any method a widget is
  asked for. A call the real game lacks therefore passes the tests (`719e2a3`).
- The whole repository arrived in one commit of 1,011 lines across 17 files
  (`719e2a3`).
