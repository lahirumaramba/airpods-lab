# NB3 Headlamp Shadows

A flat-2D WebGL2 fragment shader that turns your AirPods head angle into a real-time headlamp casting soft raymarched shadows across 2D artwork.

Each artwork under `assets/` includes three pre-baked, pixel-aligned maps so the app runs statically in the browser with no API key required:
- `color.jpg`: flat 2D artwork
- `depth.jpg`: grayscale monocular metric depth map (near = white, far = black)
- `normal.jpg`: camera-space OpenGL 3D surface normal map

## View Modes

Press `1`-`4`, `E`, or nod your head to cycle through:
1. **NB3 Shadows**: full raymarched shadows and 3D surface normal relighting
2. **Split: 2D vs NB3**: draggable curtain comparing flat 2D spotlighting against NB3 relighting
3. **NB3 X-Ray**: 3-band split showing relit 2D, Turbo-colormapped depth, and raw 3D normals
4. **Flat 2D**: baseline spotlight without depth or normals

## Regenerating Depth & Normal Maps (Optional)

The depth and normal maps were generated using Gemini Nano Banana 3 (`gemini-nano-banana-3`). If you add your own `color.jpg` artwork or want to regenerate the maps with a paid-tier Gemini API key, run from the repo root:

```bash
npm install --no-save @google/genai
GEMINI_API_KEY="your-key" node apps/nb3-headlamp/generate-assets.mjs
```
