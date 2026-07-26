import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    // Emulator round-trips are slower than plain unit tests, and the first
    // call in a file pays connection setup.
    testTimeout: 20000,
    hookTimeout: 30000,
    // The rules emulator holds shared project state; running files in
    // parallel makes seeded fixtures race.
    fileParallelism: false,
  },
});
