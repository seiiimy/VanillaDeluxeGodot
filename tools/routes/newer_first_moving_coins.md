# Newer DS 1.19 moving Star Coin replays

These are four-seat controller replays in the native Windows test core.
Start with a blank profile, play the three routes in order and use the
earned guest copy from each normal exit for the next course. Each route's
input clock starts at zero on the map. Times below are ticks on that clock.
The text files contain the precise inputs for seats 1 through 4. Hold each
row until the next change.

From the repository root, with a privately mounted 1.19 image, an unused
output directory and the test core built, run

```powershell
py -3.12 tools/check_campaign_chain.py $image $out --through A03_1 --take A01_1_coins123 --take A02_1_coins123 --take A03_1_coins123
```

Check each exit for the earned mask `0f` (all three Star Coins and the
normal exit) and a return to the map. The first observed pickup ticks in
the table use the 15-tick sampling interval of `tools/search_course.py`.

| Route | Star 1 | Star 2 | Star 3 | End tick | Exit |
| --- | ---: | ---: | ---: | ---: | --- |
| A02_1_coins123 | 1171 | 2761 | 3736 | 6380 | World 1 node 2 |
| A03_1_coins123 | 991 | 2116 | 2881 | 5020 | World 1 node 3 |

## 1-2

1. P1 brakes around tick 1030, jumps at 1057 and 1105 onto the two yellow
   platforms and jumps right at 1140 to meet the moving Star Coin.
2. Reveal the hidden block beside the ceiling pipe. P1 jumps at 2624
   onto the block and again at 2668 to run above the pipe through the
   upper passage.
3. Jump into the question block at 2899 and double back to catch its
   mushroom. Keep the growth power on the lower path and press down at
   3173 to enter the vertical pipe.
4. In the brick shaft, P2–P4 move right from 3375 to 3414 while P1
   starts a ground pound at 3395. The other three head left at 3550
   and follow P1 down. Leaving them at the top can trigger a camera
   recall. Steer right at 3695–3700 for the third Star Coin.
5. P1 recenters at 3810, jumps at 3835, pounds again at 3850 and heads
   right at 3970 into the lower exit pipe. The route rejoins the main
   course and reaches the flag with all four seats active.

## 1-3

1. P1 waits near x = 879 for the first falling platform and x = 2680 for
   the next descent. The second pickup is low enough to require waiting
   through both drops.
2. At the last bridge, P1 runs right at 2762, brakes left at 2805 and
   waits on a falling block. Run right at 2861 and jump at 2873 as the
   coin passes underneath. Jumping a few ticks early can miss the coin.
3. The run continues over the mushroom platforms and returns to the map.
   Four seats entered this level and P1 was the sole active finisher.

## Verification scope

The pickup checks also used five-step rollback on each tick from 1149
through 1177 in 1-2 and 2854 through 2889 in 1-3. Both runs reported zero
rollback mismatches. At five-tick sampling, the live moving Star Coin count
dropped from one to zero with the corresponding bit set by 1171 and 2876,
respectively. The test core SHA-256 was
`4070BB5F94C87654E29572381FCFA298A9314E07DB1AFC6005500D74660B700C`.

This evidence covers local headless simulation and the normal exits.
Separate testing is needed for online peers, other exits and four
simultaneous finishers in 1-3.
