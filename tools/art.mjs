import { spawnSync } from 'node:child_process'
const blender = process.env.BLENDER || (process.platform === 'darwin' ? '/Applications/Blender.app/Contents/MacOS/Blender' : 'blender')
const run = spawnSync(blender,['--background','--factory-startup','--python-exit-code','1','--python','art/foundry.py'],{stdio:'inherit'})
if (run.error) throw run.error
process.exitCode = run.status ?? 1
