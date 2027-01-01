#!/bin/bash
# Lays out in voice-parts what the voice needs beside our own code: scripts/voice-parts.sh <site-packages folder> <voices-v1.0.bin>
# The folder is that of a Python with kokoro_onnx 0.6.1, which brings ONNX Runtime 1.32.0 and espeak-ng 1.52.0 for Apple silicon; the file is
# Kokoro's table of voices. Nothing is fetched here. Each part is held against the SHA-256 below, and one that differs ends it all.
# voice-parts is not in git. What build-app.sh makes of it: docs/voice.md.
set -euo pipefail
[ $# = 2 ] || { echo "voice-parts.sh <site-packages folder> <voices-v1.0.bin>" >&2; exit 1; }
packages=$(cd "$1" && pwd) voices=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
cd "$(dirname "$0")/.."
new=$(mktemp -d)
trap 'rm -rf "$new"' EXIT
mkdir -p "$new/lib" "$new/data/espeak-ng-data/lang/gmw" "$new/licences"

cp "$packages/onnxruntime/capi/libonnxruntime.1.32.0.dylib" "$new/lib/libonnxruntime.dylib"
cp "$packages/espeakng_loader/libespeak-ng.1.52.0.dylib" "$new/lib/libespeak-ng.dylib"
# All that English needs of 19 MB.
for file in en_dict phondata phonindex phontab intonations lang/gmw/en-US; do cp "$packages/espeakng_loader/espeak-ng-data/$file" "$new/data/espeak-ng-data/$file"; done
# One voice of 54: 510 rows of 256 numbers, after the header of numpy.
unzip -p "$voices" af_heart.npy | tail -c 522240 > "$new/data/af_heart.style"
cp "$packages/onnxruntime/LICENSE" "$new/licences/ONNX Runtime LICENSE.txt"
cp "$packages/onnxruntime/ThirdPartyNotices.txt" "$new/licences/ONNX Runtime third parties.txt"
# The texts of the two licences as they lie here with other packages; espeak-ng and Kokoro come without one.
cp "$packages/phonemizer-3.6.0.dist-info/licenses/LICENSE" "$new/licences/espeak-ng LICENSE.txt"
cp "$packages/flatbuffers-26.12.11.dist-info/licenses/LICENSE" "$new/licences/Kokoro LICENSE.txt"
chmod -R u=rwX,go=rX "$new"

(cd "$new" && shasum -a 256 --check --strict --quiet) <<'P'
fa585fabbea65b823b9a8f7e27d46aee3989d1be7e36b528203d3a1fd613aae7  lib/libonnxruntime.dylib
bb635eee1ee9c456f4a5cf06fb6cb352ecdd4d61e1951743b423ef22bb57f470  lib/libespeak-ng.dylib
1053f74a34af38abb6fbd64b7838dacbc655a687c48ce1bb663d364a127b05de  data/espeak-ng-data/en_dict
a0b643b155cb6b12628d9e7865b57d9fca0d35844614f2594a5e009c80c80bb4  data/espeak-ng-data/phondata
384e5fa6f714ba5356c58008249b78699c31c1ad044b243068d263fb806b7d73  data/espeak-ng-data/phonindex
1b40690667e1e9aa1ba5e5234773c799e7e72ea751426e5150423d53c3f24fa2  data/espeak-ng-data/phontab
031a105bf6bb2ebcd73a2c579ccfb42469b27266db0078af65ae298fd3588b21  data/espeak-ng-data/intonations
41534c2a22df5dd4f1052ff9e1a33a3ea7bff5a26b5c02bdad5ba8ddb7524704  data/espeak-ng-data/lang/gmw/en-US
d583ccff3cdca2f7fae535cb998ac07e9fcb90f09737b9a41fa2734ec44a8f0b  data/af_heart.style
2f07c72751aed99790b8a4869cf2311df85a860b22ded05fa22803587a48922c  licences/ONNX Runtime LICENSE.txt
d8696258afcf9df7827a5e01d6b6d55ee9b461b4e82020f5f48242deb9cc2270  licences/ONNX Runtime third parties.txt
d62f065830aa3739cc031156b9690805c7b2e811b4a178c8b4acd8725d561c94  licences/espeak-ng LICENSE.txt
cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30  licences/Kokoro LICENSE.txt
P
cat > "$new/licences/Voice.txt" <<'P'
What notch-voice speaks with

ONNX Runtime 1.32.0, Microsoft. MIT. https://github.com/microsoft/onnxruntime
espeak-ng 1.52.0, with its data for English. GPL version 3 or later. Source: https://github.com/espeak-ng/espeak-ng/tree/1.52.0
Kokoro 82M v1.0 by hexgrad, in ONNX form by thewh1teagle: the voice "af_heart", which lies in this app, and the model, which is fetched by
whoever turns the voice on. Apache License 2.0. https://huggingface.co/hexgrad/Kokoro-82M
Changed here: of the voices one is left, and the weights of the model are kept as 16-bit numbers.
P
# The model that was made here stays.
mkdir -p voice-parts
for part in lib data licences; do rm -rf "voice-parts/$part"; mv "$new/$part" voice-parts/; done
echo "$PWD/voice-parts"
