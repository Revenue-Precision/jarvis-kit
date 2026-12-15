/**
 * Marketing hub (jarvis-kit templates/marketing-hub). The label on a downloaded AI image ("Indicative image ·
 * example.com", marketing.config.ts → brand.indicativeLabel), drawn onto the pixels in the bottom-right
 * corner (small, white on a translucent dark backing), so the image keeps saying what it is wherever it goes.
 * Client-only (canvas); the layout is a pure function so it can be tested.
 */

/** Where the label goes on a w × h image: font size, backing box and text position (px). */
export function labelBox(w: number, h: number, textW: (size: number) => number) {
  const size = Math.max(11, Math.round(Math.min(w, h) * 0.018));
  const padX = Math.round(size * 0.6), padY = Math.round(size * 0.38), margin = Math.round(size * 0.9);
  const bw = Math.ceil(textW(size)) + padX * 2, bh = size + padY * 2;
  const x = w - margin - bw, y = h - margin - bh;
  return { size, x, y, w: bw, h: bh, tx: x + padX, ty: y + padY + size * 0.82, r: Math.round(size * 0.3) };
}

/** Draw the label on a w × h canvas (a picture, or each frame of a clip). */
export function drawLabel(g: CanvasRenderingContext2D | OffscreenCanvasRenderingContext2D, w: number, h: number, text: string) {
  const font = (s: number) => `500 ${s}px system-ui, "Helvetica Neue", Arial, sans-serif`;
  const b = labelBox(w, h, (s) => { g.font = font(s); return g.measureText(text).width; });
  g.fillStyle = "rgba(22, 24, 26, 0.62)";
  g.beginPath();
  g.roundRect(b.x, b.y, b.w, b.h, b.r);
  g.fill();
  g.font = font(b.size);
  g.fillStyle = "rgba(255, 255, 255, 0.95)";
  g.textBaseline = "alphabetic";
  g.fillText(text, b.tx, b.ty);
}

/** The image (data URL) with the label drawn on it, in the same format. */
export async function labelImage(dataUrl: string, text: string): Promise<string> {
  const img = new Image();
  img.src = dataUrl;
  await img.decode();
  const c = document.createElement("canvas");
  c.width = img.naturalWidth;
  c.height = img.naturalHeight;
  const g = c.getContext("2d");
  if (!g) return dataUrl;
  g.drawImage(img, 0, 0);
  drawLabel(g, c.width, c.height, text);
  const jpeg = dataUrl.startsWith("data:image/jpeg");
  return c.toDataURL(jpeg ? "image/jpeg" : "image/png", 0.92);
}
