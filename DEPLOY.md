# Deployment

## Sui testnet (persistent publication)

Package `0xbad6ba71cbf88045c4c2e9887f36dc18e6420ab461282ae9c0e3c0a8ed5f6a05` (`proofs::bounty`), published with
`sui client publish --gas-budget 2000000000 --json Move` from the wallet `0x7003bfe6b3a34f2cc9b1e5333a96b3d435b85ccd64b3ae524dd19d7ce070c696`
(config dir `~/.sui-testnet`, active env `testnet`, chain id `4c78adac`). The publication is recorded in
`Move/Published.toml`; the upgrade capability is the `UpgradeCap` object
`0x9197de670734d33bc20dc3452f1228a6f210d96c41cf0c50f3dc2ae4fda20ad8`.

| step | digest |
|---|---|
| publish | `Hpp2PbWXgNRVGWfSoS2wQ1YN67CUaTquK7CUaqZ3o6oe` |
| `create` (0.1 SUI reward, statement `x^3 = 8`, deadline +1 h) — Bounty `0xa867a777ee642a633e3d147cb1619af56168f188fb55f6a6005d186ca39254b6` (shared) | `7LNoPrm9EpPa3J18NYN63ENFv2HxEBMRZw5P3Snp5mKa` |
| `submit(bounty, "proof-hash-1", 0x6)` | `6pRpd8ptj1XS1iLQ21ZJZvisjwiAWu9TJH265gad1uxh` |
| `accept(bounty, 0)` | `3vacgYLzZBcPJJ6QG336n5UQteqYmcm2ZnkECd72zitz` |

All four transactions: `status: success`. Balance after the run: 0.94 SUI.

```
SUI_CONFIG_DIR=~/.sui-testnet sui client publish --gas-budget 2000000000 --json Move
PKG=0xbad6ba71cbf88045c4c2e9887f36dc18e6420ab461282ae9c0e3c0a8ed5f6a05
sui client ptb --split-coins gas [100000000] --assign coins \
  --move-call $PKG::bounty::create coins.0 '"x^3 = 8"' $DEADLINE_MS @0x6 --gas-budget 300000000
sui client call --package $PKG --module bounty --function submit --args <bounty> '"proof-hash-1"' @0x6 --gas-budget 200000000
sui client call --package $PKG --module bounty --function accept --args <bounty> 0 --gas-budget 200000000
```

## Sui mainnet

Not deployed. It needs a funded mainnet wallet in a config dir of its own (`SUI_CONFIG_DIR=~/.sui-mainnet`), active
env `mainnet`, and the same three commands with `sui client publish --gas-budget 2000000000 --json Move` (a package
publish costs ~1.03 SUI of computation). The `UpgradeCap` created by that publish is the authority over the package:
keep it in a wallet you control, or make the package immutable with
`sui client call --package 0x2 --module package --function make_immutable --args <UpgradeCap>` once the publication is
final. The `Move/Published.toml` file will then carry a `[published.mainnet]` entry; commit it.
