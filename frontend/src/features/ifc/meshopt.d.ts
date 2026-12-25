declare module 'three/examples/jsm/libs/meshopt_simplifier.module.js' {
  export const MeshoptSimplifier: { ready: Promise<void>; supported: boolean; simplifyWithAttributes(indices: Uint32Array, positions: Float32Array, pstride: number, attributes: Float32Array, astride: number, weights: number[], lock: Uint8Array | null, target: number, error: number, flags?: string[]): [Uint32Array, number] }
}
