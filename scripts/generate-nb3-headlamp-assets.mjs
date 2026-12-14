#!/usr/bin/env node
/**
 * AirPods Lab — Reproducible Nano Banana 3 (`gemini-nano-banana-3`) Visual Perception Asset Generator
 *
 * Generates flat 2D gallery images + pixel-aligned Monocular Metric Depth Maps + Camera-Space OpenGL 3D Surface Normal Maps
 * for `apps/nb3-headlamp/` (Flat-2D AirPods Headlamp with real-time 2D screen-space raymarched shadows & relighting).
 *
 * Usage (requires Paid-tier GEMINI_API_KEY and `@google/genai` >= 3.8.0):
 *   npm install --no-save @google/genai
 *   GEMINI_API_KEY="..." node scripts/generate-nb3-headlamp-assets.mjs
 */

import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = join(__dirname, '..');

const ARTWORKS = [
  { id: 'owl-plaque', aspectRatio: '3:4', sourceFile: 'color.jpg' },
  { id: 'banana-drake', aspectRatio: '3:4', sourceFile: 'color.jpg' },
  { id: 'alchemist-desk', aspectRatio: '16:9', sourceFile: 'color.jpg' },
  { id: 'tokyo-alley', aspectRatio: '16:9', sourceFile: 'color.jpg' },
];

async function main() {
  if (!process.env.GEMINI_API_KEY) {
    throw new Error('Set Paid-tier GEMINI_API_KEY before running.');
  }
  const { GoogleGenAI } = await import('@google/genai');
  // Opt in to v1beta for lossless image/png output on dense visual perception maps
  const ai = new GoogleGenAI({
    apiKey: process.env.GEMINI_API_KEY,
    httpOptions: { apiVersion: 'v1beta', timeout: 300_000 },
  });

  for (const art of ARTWORKS) {
    const dir = join(ROOT, 'apps', 'nb3-headlamp', 'assets', art.id);
    mkdirSync(dir, { recursive: true });
    const imgB64 = readFileSync(join(dir, art.sourceFile)).toString('base64');

    console.log(`[NB3] Generating metric depth map for ${art.id}...`);
    const depth = await ai.interactions.create({
      model: 'gemini-nano-banana-3',
      input: [
        { type: 'image', mime_type: 'image/jpeg', data: imgB64 },
        {
          type: 'text',
          text: 'Generate a pixel-aligned pure grayscale monocular metric depth map (near = bright white, far = dark black, smooth continuous 3D surface volumes, no cropping or shifting).',
        },
      ],
      response_modalities: ['image'],
      generation_config: { thinking_level: 'high' },
      response_format: { type: 'image', mime_type: 'image/jpeg', aspect_ratio: art.aspectRatio, image_size: '2K' },
    });
    if (depth.output_image?.data) {
      writeFileSync(join(dir, 'depth.jpg'), Buffer.from(depth.output_image.data, 'base64'));
    }

    console.log(`[NB3] Generating camera-space 3D surface normals for ${art.id}...`);
    const normals = await ai.interactions.create({
      model: 'gemini-nano-banana-3',
      input: [
        { type: 'image', mime_type: 'image/jpeg', data: imgB64 },
        {
          type: 'text',
          text: 'Generate a pixel-aligned camera-space OpenGL 3D surface normal map (+X red right, +Y green up, +Z blue toward camera, no cropping or shifting).',
        },
      ],
      response_modalities: ['image'],
      generation_config: { thinking_level: 'high' },
      response_format: { type: 'image', mime_type: 'image/jpeg', aspect_ratio: art.aspectRatio, image_size: '2K' },
    });
    if (normals.output_image?.data) {
      writeFileSync(join(dir, 'normal.jpg'), Buffer.from(normals.output_image.data, 'base64'));
    }
  }
  console.log('✅ All NB3 metric depth & 3D surface normal maps generated.');
}

main().catch((err) => {
  console.error('NB3 generation error:', err.message || err);
  process.exit(1);
});
