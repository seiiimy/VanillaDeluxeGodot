# Native mobile cart preview

This is an opt-in part of the `VDMobileCourse` Godot extension for iOS and Android. It connects the existing four-seat input and rail simulation to the map preview. The component has been cross-compiled for both ARM64 targets. It has not run on a device.

## Move from an entrance through a ride

Open a verified area with one to four seats. Call `start_walk()` once and `step_course(buttons, layouts)` once per input frame. Each button word is the current held input for the same slot throughout the area. The native frame latch derives edges. Continue submitting one word per configured slot even after a fall. For example, after opening an area with four seats, the client can advance it as follows.

```gdscript
func advance_area(preview, buttons: PackedInt32Array, layouts: int) -> Dictionary:
    if not preview.step_course(buttons, layouts):
        return {}
    return preview.cart_info()
```

`walking_mask` identifies seats on foot. `walkers` gives each slot's current position, velocity and ground contact. `occupied_mask` identifies riders. `fallen_mask` records seats that dropped below the room. `live` refers only to the cart. The preview samples parked vehicles in course order, keeps used carts out of later boarding attempts and resumes walking on release. The original release coordinates remain in `released` until another ride begins.

The small-player path covers steering, run input, jumping, flat tiles, quadrant masks, top-only surfaces and sloped floors. The floor solver uses the 19 native depth profiles, including half-column steep slopes. It checks the swept landing interval and follows a connected incline only while supported. It assumes the default character order and uses the first entry positions before any scripted entrance motion. The camera follows the leading active walker along the last rail direction. Slope-specific acceleration, angled ceilings, moving ground, scripted entrances and full character rendering remain open.

When a walker falls and another seat survives, the preview draws a return bubble. `cart_info().bubbles` supplies coordinates, seat and elapsed ticks. Press A, B, X or Y after 60 ticks to return. At 300 ticks the preview attempts to drop automatically. If the body would overlap a wall, the bubble keeps searching. A bubble follows the shared cart without controlling it and can release once a teammate is on foot. A returned walker reports `protection_frames` for the host damage handler. If nobody survives, use the checkpoint action instead. Positions, timers and release inputs participate in the 32-tick correction window. These changes have no device or gameplay results.

## Touch and microphone input

Use `step_course_input(buttons, layouts, pens)` in place of `step_course` for frames with stylus or microphone data. Pass a `PackedInt32Array` of X and Y pairs in seat order, including inactive seats. For example, `PackedInt32Array([-1, -1, 72, 105])` releases the first seat's stylus and touches the second seat's screen at (72, 105). Coordinates are in the 256 × 192 touch surface after display and hinge conversion. Invalid counts or coordinates reject the whole frame.

The low 12 bits of each button word hold the buttons. Bits 12 to 14 use RunnerSource's microphone level from 0 to 7. Seat one supplies the hardware microphone and hardware stylus. Each participant also receives its own touch through the native input latch. Retain both arrays for replay after a correction. This interface accepts input samples supplied by the host and does not open a microphone or request device permissions.

## Supply positions from an external player controller

After opening a verified campaign area, call `preview.board_cart(PackedInt32Array(), 15)` for a four-seat entrance. The empty array selects the actual entrance coordinates. Mask bits 0 through 3 mark players eligible to board. Exclude seats that are in a bubble, leaving the room or otherwise unavailable. A single eligible rider touching the cart brings the eligible party aboard. Check the result before calling `step_cart`.

For players approaching on foot, pass three signed 20.12 values per configured seat in slot order, including placeholders for inactive seats. Supply foot X, foot Y and vertical speed, with positive Y pointing up. One pixel is 4096 units. The displayed positions in `course_info().starts` and `cart_info().riders` instead use pixels with positive Y pointing down. The caller supplies movement between boarding attempts.

Both platforms check carts in course order. A rising player misses a parked cart. Automatic entrance carts use the wider catch area. A rejected attempt does not advance the clock or discard corrections. To select an arbitrary cart for inspection, use the separate developer method below.

## Inspect a specific cart

Open an unmodified, player-supplied Newer DS 1.19 image using the existing file import and verification path. Flat index 28 contains two carts. Indices 29, 169 and 170 contain additional cart placements. The list in `course_info().carts` contains course object indices. The client reads the texture bank directly from the retained cartridge buffer.

```gdscript
var preview = VDMobileCourse.new()

func begin_ride(verified_image: PackedByteArray) -> bool:
    if not preview.open_course(verified_image, 28, -1, 4, true):
        return false
    for object_index in preview.course_info().carts:
        if preview.start_cart(object_index):
            return true
    preview.stop()
    return false

func advance_ride(buttons: PackedInt32Array, layouts: int, riders: int) -> PackedByteArray:
    if not preview.step_cart(buttons, layouts, riders):
        return PackedByteArray()
    return preview.game_image()
```

Call `advance_ride` once per simulation tick on the owning thread. Supply one 12-bit controller word per configured seat in slot order. Bit *i* in `layouts` selects that seat's alternate jump/run layout. Bit *i* in `riders` places that seat in the shared cart. Four occupied seats use mask 15. Hold a jump button for height. Only the initiator's release shortens a shared jump. The other riders retain their individual crouch inputs.

`game_image()` returns a single 256 × 192 RGBA8 picture. The existing `image()` retains both displays in its 256 × 384 layout. Reading either image again does not advance the game. After the first successful step, `cart_info()` gives camera offsets, motion, jump owner mask, direction and per-seat positions. Each position uses world pixels, positive down. Subtract `left` and `top` to position a rider in the image. Check `live` to detect the end of the ride. `draw_map()` leaves ride mode and `stop()` releases the mounted image.

The cart uses the desktop fixed-point slope alignment and camera look-ahead. A cart boarded on foot accelerates over 100 grounded ticks. An entrance cart begins at speed.

The ride uses the mounted area's enemy rail placements. B04_1 has five enemy carts and a stake, and H10_2 has one enemy cart. These counts come from the supplied course tables. They do not establish that a ride has been completed.

`cart_info()` reports `enemy_carts` as the placement count. An airborne stomp increments `stomps` and sends the enemy falling. A body hit increments `hits`, sets `damaged` and starts 50 ticks of protection in `blinking`. Another unprotected hit while damaged sets `wrecked`, removes all riders and ends the ride. A small rider touching a checkpoint sets its bit in `checkpoint_mask` and repairs the cart on the first activation. The stake uses the default seat order for its flag color. Corrections rewind the enemies, checkpoint, damage and counters with the vehicle.

The preview exposes seat anchors for a character renderer. Full walking simulation, rendering characters, other enemy types, repair items, transitions, network play and full game rollback remain outside this preview.

## Return control at a cart exit

After the final successful step, read `cart_info()` before drawing another area or starting another ride. A nonzero `exit_zone` identifies which of the two configured zones released the party. A stopped ride alone does not count as an exit. The `released_mask` records the seats to restore. For each entry in `released`, restore the original slot at its X and Y in world pixels, then apply the common `vx` and `vy` in pixels per tick, positive down. A grounded release gives a four-pixel upward launch. An airborne release preserves the vertical velocity. The cart no longer draws or accepts input, and `riders` is empty.

The release tick is part of the correction window. Rewinding it restores the occupied seats and rail state. When using `step_course`, the same snapshot restores the walkers, fallen seats and spent vehicles. External character controllers must rewind their own state. The host authorizes area changes with `follow_link`.

## Correcting a late input

Keep the last 32 controller samples, seat masks and layouts on the client. To correct an input three ticks ago, check that `cart_info().rewindable >= 3`, call `rewind_cart(3)` once, then submit the three corrected samples to `step_cart` in order. A failed rewind leaves the ride unchanged. An explicit start or map draw clears the rewind count. Automatic boarding and release keep the current timeline. If a replacement cart has no usable room, the previous ride and history remain available.

Each entry contains the rail state, jump owner and edge history, ducking, wheel and camera state before that input. A correction also restores all four local pads, their layouts, participant and slot edge histories, repeat timers and the hardware button and stylus latch. A failed simulation step restores the same fields. The snapshots stay in local memory. The first corrected tick produces a new picture. Image calls return empty while a corrected tick is pending. The hardware clock continues forward. Audio, other actors and network transport remain outside this cart rewind.

## Restarting after a wreck or a fall

When all movement has stopped and `cart_info().can_retry` is true, offer Retry. Call `retry_checkpoint()` once and clear buffered input corrections on success. Resume with the next `step_course` sample. The party returns to the last surviving flag tick with its riders, rail, input edges and enemy state. A new picture is available after stepping. Rewinding before flag contact removes that retry point. Explicit course starts clear both points. Checkpoints last only for the current preview session.

## Following an entrance

After `open_course`, read `course_info().links`. Each row includes the original table `index`, source `id`, position, room, kind and flags plus the destination world, course, area, flat resource and entry ID. The list describes data in the supplied image. It does not decide which doors the player may enter.

Once the host has accepted a transition, call `follow_link(row.index)` between frames. Use the row index from this area, not the destination entry ID or the filtered array position. On success refresh `course_info()`, discard the old correction buffer and call `step_course` with the same party size. The loader keeps the campaign origin when a link points into a different course's file or the five link battle slots. A direct `open_course` still rejects link battle indices. A missing entry fails before replacing the room. On failure inspect `course_info()` and reopen the card if the result is empty.

For gameplay use `cart_info().walkers[n].requested_link`. A nonnegative value means the walker's directional input and body overlap an eligible door or normal pipe. Use the walker's `slot` when calling `enter_requested(slot)`. This rechecks input, floor or ceiling contact, room, entry bounds and seat exclusions at the confirmed tick. Only accept one request per tick. On arrival the preview ignores each previously held direction for entrance requests until that seat releases it. Walking and unrelated directions remain responsive. A party crossing starts a new correction window. Bubble seats cannot initiate a transition.

The host still needs scripted locks, entry animations, progress and cross-area network synchronization. Tiny-only pipes, path entrances and deferred slot handles are excluded from ordinary walking transitions. No new runtime coverage is claimed for this API.
