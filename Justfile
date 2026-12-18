

ffi-gen target:
  #!/usr/bin/env bash
  set -euo pipefail
  project_dir="packages/{{target}}"
  cd "$project_dir"
  for file in $(find ffigen -name "*.yml" -o -name "*.yaml"); do
    echo "Generating FFI bindings for $file"
    dart run ffigen --config "$file" -v severe
  done

# Re-vendor the libwebp release pinned in packages/libwebp/lib/src/libwebp_source.dart and regenerate its bindings.
libwebp-vendor:
  cd packages/libwebp && dart run tool/vendor_libwebp.dart && dart run tool/ffigen.dart
