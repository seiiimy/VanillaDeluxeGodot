#pragma once
class WorldObject;
namespace newer {
void spawn_event_shot(int x, int y, unsigned param);
unsigned spawner_phase(const WorldObject *object);
}
