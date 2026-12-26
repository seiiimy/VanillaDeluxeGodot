// wasm-ld has no COFF /alternatename. The wasm C++ ABI returns "this".
#pragma once
extern "C" {
void _Z17HaltWithRegistersv();
__attribute__((weak)) void HaltWithRegisters() { _Z17HaltWithRegistersv(); }
#define FORWARD_METHOD(name, target) \
    void *target(void *); \
    __attribute__((weak)) void *name(void *self) { return target(self); }
FORWARD_METHOD(_ZN30WigglerTexturePatternAnimationC1Ev, _ZN19AnimationHolderBaseC1Ev)
FORWARD_METHOD(_ZN30WigglerTexturePatternAnimationC2Ev, _ZN19AnimationHolderBaseC2Ev)
FORWARD_METHOD(_ZN30WigglerTexturePatternAnimationD1Ev, _ZN19AnimationHolderBaseD1Ev)
FORWARD_METHOD(_ZN30WigglerTexturePatternAnimationD2Ev, _ZN19AnimationHolderBaseD2Ev)
FORWARD_METHOD(_ZN6RibbonC1Ev, _ZN6RibbonC2Ev)
#undef FORWARD_METHOD

void *_Z26InitAnimationFileAndReturnPvj(void *, unsigned);
void *_Z37SetAnimationFileIdGlobalAndReturnFileP20ReferenceCountedFile(void *);
void *_Z22InitModelFileAndReturnPvj(void *, unsigned);
void *_Z33SetModelFileIdGlobalAndReturnFileP20ReferenceCountedFile(void *);
__attribute__((weak)) void *_ZN13AnimationFileC1Ej(void *self, unsigned id) {
    return _Z26InitAnimationFileAndReturnPvj(self, id);
}
__attribute__((weak)) void *_ZN13AnimationFileD1Ev(void *self) {
    return _Z37SetAnimationFileIdGlobalAndReturnFileP20ReferenceCountedFile(self);
}
__attribute__((weak)) void *_ZN9ModelFileC1Ej(void *self, unsigned id) {
    return _Z22InitModelFileAndReturnPvj(self, id);
}
__attribute__((weak)) void *_ZN9ModelFileD1Ev(void *self) {
    return _Z33SetModelFileIdGlobalAndReturnFileP20ReferenceCountedFile(self);
}
}
