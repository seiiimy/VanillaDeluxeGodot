# Valores extraídos de Mario vs Luigi v2.2.0.1 (resources.assets, Quantum assets)
Unidades Quantum: FP 16.16, tiles/s y tiles/s² (1 tile = 16 px).

## ProjectileAsset
| Proyectil | Speed | BounceStrength | Gravity | flags (Bounce,DestroyOn2ndBounce,DestroyOnHit,Lock45,InheritVel,HasCollision) |
|---|---|---|---|---|
| Fireball | 6.5 | 6.75 | -43.164 | bounce=1, 2nd=0, hit=1, 45°=1, inherit=1, coll=1 |
| Iceball  | 4.25 | 6.75 | -21.582 | 1,1,1,1,1,1 |
| Hammer   | 15.0 | 3.0 | -37.512 | 0,0,0,0,0,1 |

## MarioPlayerPhysicsInfo (cola)
- ProjectileVolleySize 2, VolleyFrames 75, DelayFrames 6, MaxProjectiles 6
- PropellerSpinFrames 30, PropellerLaunchVelocity 6.0, PropellerLaunchFrames 60
- GroundpoundStartFrames 16 (Mega 24), MegaMushroomStepInterval 18, IceBlockPickupFreezeFrames 20

## Items (PowerupAsset: Speed, BounceStrength, TerminalVelocity)
Mushroom 1.5/1/-1 · Fire 3/-2.125/0.125 · Ice 1/-1/1 · Mini 0.5/1/-2.25 · Hammer 0.875/-2/1 · Propeller 1.5/0.75/-1 · BlueShell 2/-0.75/0.5
