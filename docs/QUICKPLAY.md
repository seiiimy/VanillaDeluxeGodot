# Quick Play, visitors and rivals

One press in the main menu and you play with somebody. There is no server, no account and no list of ours: the PCs find each other in the
public address book that file sharing programs keep together (Mainline DHT, BEP 5 and 44), and then talk to each other directly.

## For players

* **Quick Play** looks for open games for 8 or 17 seconds (by chance, so that two who press at the same time find each other). With an answer
  you float into that game in a bubble. Without one your own game starts, the file you played last, and others can join you there.
* **Who Can Join Me?** (options, and the menu over the game): Nobody (as it comes), Friends (with the six letters shown there) or Anyone.
  It can be changed at any time. While a game is open a small sign says so.
* Co-op players keep separate adventures at confirmed map saves. Guests can disable personal credit or select a file before joining. Rival visits do not earn story credit.
* You can send a visitor home (he may come back) or block him. Blocking keeps the number of his PC (`user://online.json` on yours) and, as long as
  your program runs, the address he came from. That keeps away everybody who does nothing about it. Whoever deletes his own files gets another
  number, and with another internet address he can come again: without accounts nobody can do more than that.
* **Rivals** (Let Rivals In, off as it comes, only with Anyone): see below.
* The first time, one page says that players you meet can see the IP address of your PC. There is no chat. Names are short and printable.

### Leaving, crashes, lost connections (every online co-op game, rooms with a code too)

* Whoever leaves, crashes or loses the connection: the game goes on for the others at once. His figure floats away.
* Also when it was the first player. The one who joined first keeps the game from then on, under the same code. The original host’s personal file stays on that computer. Continuing guests keep their own confirmed adventure through the separate story channel.
* A free place can be taken at any time: by a friend with the code, with Join on Discord, by Quick Play when Anyone may join.
* A lost connection is made again by itself ("Connecting again..."). The place is kept for two minutes. "Play On Alone" and "Leave" are always there,
  and after ten seconds he plays on alone by himself. As soon as the line is back he is with the others again; what he did alone is gone then.
* After a crash the next start asks once "Join the game again?", up to ten minutes later. What is kept for that: the code and the time, in
  `user://online.json`. It is deleted when it was asked or when the game was left as usual.

### Who may do what

In a room of friends everybody's progress counts. In somebody's own game (Who Can Join Me?) the visitors play along fully, too: the flag, pipes, doors,
Star Coins, the middle flag and the key of the boss. Only the map, the menus, the cannon to another world and the file are for the player whose game
it is. The picture shows everybody as long as they fit in, and holds them at its edges. It never holds the host for a visitor: who falls behind is
fetched in his bubble. A rival takes nothing and leads nowhere.

### Rivals

* One rival at a time, and only in a level.
* Jump on him or hit him with a fireball and he loses one of three tries. He comes back in his bubble. With no try left he is out.
* A rival who jumps on you takes your power-up away. When you are small you are only pushed.
* A life that is lost while a rival is in the level is not taken from the counter.
* He wins when you lose a life, you win when he has no try left or when you take the flag. Then he leaves by himself.

Save states, cheats and achievements rest while a game is open.

## How it works

| Part | Where |
| --- | --- |
| Address book (BEP 5, 43, 44: signed notes that can change) | `core/net/book.*` |
| The list of open games, letters to a host and answers, six letters | `core/net/openlist.*` |
| Host, visitors, search, handing the game over | `core/net/visit_net.*` |
| Rules of the game: who counts, coming and going, rivals, the description of a start | `core/coop/coop_visit.cpp`, `visit.h` |
| Screens | `scripts/net/open_play.gd`, `scripts/ui/screens/quick_screen.gd`, `wait_screen.gd`, `join_screen.gd` |

**The list.** Every half hour has four shelves. Their keys follow from the name of the list and the time, so everybody finds them. A line has 41
bytes: the public key of the host, the time, free places, some flags, and a small proof of work (19 bits) against rubbish. There are no addresses in
it. Whoever wants to join writes a letter that only this host can open (his addresses, name, version, and two numbers made from a secret of his PC:
one for the block list, one that is different for each game and gives him his old place back). The host keeps and hands on only marks (hashes) of
them, so nobody can come in the name of somebody else. The answer can only be read by him. A line that is older than some minutes counts as gone. The code of six letters is made into a key
with Argon2 and leads to the same kind of note, so a guess costs time and the list does not show it.

**Joining a running level.** The memory of another PC is never loaded. An open game starts anew, unseen, whenever the map or the card "World
1-1" begins, from a description of about 950 bytes (file, lives, power-ups, random numbers) that each PC makes itself and that is checked number by
number when it comes from outside: every number has a limit, and a level has to belong to a place of the map. Who joins starts from that description, plays the buttons since then as fast as his PC can, unseen, and is
in the game. A level that has been running for too long (`WAY_BACK_LONGEST`) is joined at its end.

**The host never waits.** His game runs at 60 steps a second whatever the others do. Buttons of others count when they arrive within ten steps, else
from the next open step on. What counted is the record, and everybody else plays exactly that, and guesses ahead of it.

**Handing over.** The guests know each other and keep a way to each other open. When the host says goodbye, or is silent for 1.5 seconds, they tell
each other how far their records go. The one who came first goes on with the longest one. With only two players the one who is left plays on alone after
less than three seconds, with more after ten when all of them are silent (it can be his own line). When a cut line is back and both sides have a game, whoever is alone goes back to the other one; when both are alone, the one
who took over later goes back to the first host, so his file goes on.

## Limits

* Two PCs behind difficult routers (each connection gets another port) do not find a way to each other. Quick Play leaves such games out.
* Networks that let no UDP through cannot use it. The page says so.
* Whoever keeps a note for others in the address book sees the address of the PC that wrote it. That is how that network works.
* Somebody could overwrite a shelf. The hosts look and write themselves again.
* When the host is gone and two guests have no way to each other, each of them plays on alone.
* Rooms with a camera for each player ("Own Cameras") still use the older engine: when the friend leaves, the host plays on. When the host leaves,
  the game ends, and nobody can join while it runs.
* Save files of the first player are not continued by the others (see above).

## Testing

* `VD_MUTE=1` without a list of its own never touches the public address book.
* `py -3.12 core/net/build.py open_test book_server` and `core/build/net/open_test.exe`: list, letters, codes with a made-up address book.
* `core/build/visit_test.exe` (rules, restart, joining, going back in time) and `visit_net_test.exe` (several programs, `--space`, `--book`).
* Wrong data on purpose: `py -3.12 core/net/build.py read_test`, then `core/build/net/checked/read_test.exe SEED ROUNDS` (packets, letters, lines, address
  cards, answers of the address book; built with the address checker, needs `clang_rt.asan_dynamic-x86_64.dll` beside it) and
  `visit_test.exe ROM --save FILE --starts starts.bin`, `py -3.12 core/coop/tests/fuzz_visit.py ROM starts.bin FIRST COUNT PROGRAMS` (start descriptions).
* `scripts/net/tests/open_program.tscn`: whole programs, driven by `VD_STEPS`. Needs `book_server.exe PORT SECONDS`.
* `core/build/net/open_tool.exe`: the real address book, always in a list whose name begins with `vd-test-`.
