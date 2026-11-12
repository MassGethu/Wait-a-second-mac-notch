# Sourced by the other scripts. Picks the Swift toolchain without changing any system setting:
# full Xcode if it is installed (via DEVELOPER_DIR, so no `sudo xcode-select` is needed),
# otherwise whatever `xcode-select -p` points at (Command Line Tools on a fresh Mac).
if [[ -z ${DEVELOPER_DIR:-} ]]; then
  for candidate in /Applications/Xcode.app /Applications/Xcode-beta.app; do
    if [[ -d $candidate/Contents/Developer ]]; then
      export DEVELOPER_DIR=$candidate/Contents/Developer
      break
    fi
  done
fi
ACTIVE_DEVELOPER_DIR=${DEVELOPER_DIR:-$(xcode-select -p)}
if [[ $ACTIVE_DEVELOPER_DIR == */CommandLineTools ]]; then
  TOOLCHAIN=clt
else
  TOOLCHAIN=xcode
fi
echo "Using $ACTIVE_DEVELOPER_DIR ($TOOLCHAIN)" >&2
