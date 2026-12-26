# Devnet run

Wallet: a fresh ed25519 address in its own config dir (`SUI_CONFIG_DIR=~/.sui-devnet`, never the default `~/.sui`),
funded from the devnet faucet (10 SUI). Devnet publishes are ephemeral, so the package was published with
`sui client test-publish --build-env testnet Move --gas-budget 2000000000` (the first attempt with 0.4 SUI was
refused: minimum 1.031 SUI for a package publish).

## `proofs::bounty` on devnet

| step | digest |
|---|---|
| publish (`test-publish`) — package `0x66a6a223a2db93c812fb1e99c94a9dfb653f2715ec8cde2e6e58a5ebb9db82a9` | `AjvcUZXj7RuCEUCJ3cxFubC6knoSgDoDTHz3Wza5z95m` |
| `create(1 SUI, "x^3 = 8", now + 1 h, 0x6)` — Bounty `0xb9ef6c03be0ec574f8c96801baab62d9ddc15dd674479af681ed524eb64f1183` (shared, initial version 8054752) | `2MnHuYxacPzLnCuxcXHHD1bpw7Mm2tQCyUzCMkRx4hpN` |
| `submit(bounty, "proof-hash-1", 0x6)` | `6LE2zmrq4ELAT3Spn3ikbDv6N6Q7N317jd2ShrYXtcRU` |
| `accept(bounty, 0)` | `28opTWX4UkjBm6qcoe3DL8uKVjHFSdrUjeJjLtacLb3V` |

Commands (same wallet as owner and author; the reward coin came from splitting the gas coin in the PTB):

```
PKG=0x66a6a223a2db93c812fb1e99c94a9dfb653f2715ec8cde2e6e58a5ebb9db82a9
sui client ptb --split-coins gas [1000000000] --assign coins \
  --move-call $PKG::bounty::create coins.0 '"x^3 = 8"' $DEADLINE_MS @0x6 --gas-budget 400000000
sui client call --package $PKG --module bounty --function submit --args <bounty> '"proof-hash-1"' @0x6 --gas-budget 300000000
sui client call --package $PKG --module bounty --function accept --args <bounty> 0 --gas-budget 300000000
```

All four transactions: `status: success`.
