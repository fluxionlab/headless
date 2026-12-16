=== moon test -v --target native ./src ===
./_build/native/debug/test/fluxionlab/headless/headless.blackbox_test.exe headless_test.mbt:0-1/README.mbt.md:0-1
[fluxionlab/headless] test headless_test.mbt:2 ("workspace smoke check with @delta runtime") ok
[fluxionlab/headless] test README.mbt.md:48 ("readme: unified facade end-to-end composition and zero-leak disposal") ok
Total tests: 2, passed: 2, failed: 0.
=== moon test -v --target js ./src ===
/Users/draco/.nvm/versions/node/v26.13.0/bin/node --enable-source-maps ./_build/js/debug/test/fluxionlab/headless/headless.blackbox_test.js headless_test.mbt:0-1/README.mbt.md:0-1
[fluxionlab/headless] test headless_test.mbt:2 ("workspace smoke check with @delta runtime") ok
[fluxionlab/headless] test README.mbt.md:48 ("readme: unified facade end-to-end composition and zero-leak disposal") ok
Total tests: 2, passed: 2, failed: 0.
=== moon test -v --target wasm-gc ./src ===
moonrun '--test-args=headless_test.mbt:0-1/README.mbt.md:0-1' ./_build/wasm-gc/debug/test/fluxionlab/headless/headless.blackbox_test.wasm --
[fluxionlab/headless] test headless_test.mbt:2 ("workspace smoke check with @delta runtime") ok
[fluxionlab/headless] test README.mbt.md:48 ("readme: unified facade end-to-end composition and zero-leak disposal") ok
Total tests: 2, passed: 2, failed: 0.
