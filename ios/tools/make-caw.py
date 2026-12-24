"""The crow caw now comes from the same synthesizer the web page uses (ios/tools/caw-synth.js).
Render it with Node and convert to CAF:
  node -e "eval(require('fs').readFileSync('ios/tools/caw-synth.js','utf8')+';process.stdout.write(Buffer.from(synthCaws(22050,3).buffer))')" > caw.f32
  ffmpeg -f f32le -ar 22050 -ac 1 -i caw.f32 -c:a pcm_s16le ios/MetalAlarm/Resources/Sounds/crow-caw.caf
"""
