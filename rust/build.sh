set -e
P=/storage/emulated/0/Godot/Projects/trader-life-simulater
export CARGO_TARGET_DIR=$HOME/trader_build

cd "$P/rust/trader_rust"
cargo build

mkdir -p "$P/bin/android"
cp "$CARGO_TARGET_DIR/debug/libtrader_rust.so" "$P/bin/android/"
echo "Built and copied to bin/android"