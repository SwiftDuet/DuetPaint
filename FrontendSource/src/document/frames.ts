import type { Frame } from "../bridge/DocumentWindow"

/** The bytes of a base64 string. */
function decodeBase64(text: string): Uint8ClampedArray<ArrayBuffer> {
  const native = (Uint8Array as unknown as { fromBase64?: (text: string) => Uint8Array<ArrayBuffer> }).fromBase64
  if (native) {
    const bytes = native.call(Uint8Array, text)
    return new Uint8ClampedArray(bytes.buffer, bytes.byteOffset, bytes.byteLength)
  }
  const binary = atob(text)
  const bytes = new Uint8ClampedArray(binary.length)
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i)
  return bytes
}

/**
 * Puts a piece of the image, as Swift sent it, over the canvas, which keeps the copy that the page shows. The canvas
 * takes the size of the image first if it's not the same, which also clears it: Swift sends all of the image then.
 */
export function applyFrame(canvas: HTMLCanvasElement, frame: Frame): void {
  if (frame.width === 0 || frame.height === 0) return
  if (canvas.width !== frame.imageWidth || canvas.height !== frame.imageHeight) {
    canvas.width = frame.imageWidth
    canvas.height = frame.imageHeight
  }
  const pixels = new ImageData(decodeBase64(frame.pixels), frame.width, frame.height)
  canvas.getContext("2d")!.putImageData(pixels, frame.x, frame.y)
}
