#pragma once
// Match the actual return type in ov040. The original declaration drops it,
// which would create a trapping WebAssembly call even if the result is unused.
int LoadKoopaKeyNsbmd();
