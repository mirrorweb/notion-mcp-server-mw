import * as esbuild from 'esbuild';
import { chmod, mkdir } from 'fs/promises';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';

const __dirname = dirname(fileURLToPath(import.meta.url));

async function buildOAuth() {
  // Ensure bin directory exists
  try {
    await mkdir('bin', { recursive: true });
  } catch (error) {
    // Directory might already exist, ignore
  }

  // Build the original CLI (for backward compatibility)
  await esbuild.build({
    entryPoints: [join(__dirname, 'start-server.ts')],
    bundle: true,
    minify: true,
    platform: 'node',
    target: 'node18',
    format: 'esm',
    outfile: 'bin/cli.mjs',
    banner: {
      js: "#!/usr/bin/env node\nimport { createRequire } from 'module';const require = createRequire(import.meta.url);" // see https://github.com/evanw/esbuild/pull/2067
    },
    external: ['util'],
  });

  // Build the OAuth-enabled CLI
  await esbuild.build({
    entryPoints: [join(__dirname, 'start-oauth-server.ts')],
    bundle: true,
    minify: true,
    platform: 'node',
    target: 'node18',
    format: 'esm',
    outfile: 'bin/oauth-cli.mjs',
    banner: {
      js: "#!/usr/bin/env node\nimport { createRequire } from 'module';const require = createRequire(import.meta.url);" // see https://github.com/evanw/esbuild/pull/2067
    },
    external: ['util'],
  });

  // Make both output files executable
  await chmod('./bin/cli.mjs', 0o755);
  await chmod('./bin/oauth-cli.mjs', 0o755);

  console.log('✅ Built both standard and OAuth-enabled CLI tools');
  console.log('   Standard CLI: bin/cli.mjs');
  console.log('   OAuth CLI: bin/oauth-cli.mjs');
}

buildOAuth().catch((err) => {
  console.error('Build failed:', err);
  process.exit(1);
});