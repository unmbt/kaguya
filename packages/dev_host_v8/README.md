# `unmbt/kaguya-dev-host-v8`

Development-only native V8 HMR host bridge for [`unmbt/kaguya`](../../README.md), powered by [`unmbt/v8`](https://github.com/unmbt/mbt-v8).

> This package lives in a standalone workspace (`packages/dev_host_v8/moon.work`) so production Release builds of `unmbt/kaguya` carry **zero dependency on V8**.

## Local Setup & Testing

```bash
cd packages/dev_host_v8
moon update
moon check --target native --deny-warn .
moonx .mooncakes/unmbt/v8/scripts/fetch_v8.mbtx --consumer
moon test --target native -v .
```

> Do not commit machine-local V8 linker flags patched into `packages/dev_host_v8/moon.pkg` by `--consumer`.
