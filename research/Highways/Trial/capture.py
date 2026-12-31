#!/usr/bin/env python3
"""Replay native inspection cameras on two separate applications."""
import argparse, concurrent.futures, json, os, subprocess
from pathlib import Path
cli=argparse.ArgumentParser(description=__doc__)
cli.add_argument('manifest',type=Path)
cli.add_argument('side',choices=['before','after'])
cli.add_argument('--app',type=Path)
cli.add_argument('--jobs',type=int,default=2)
cli.add_argument('--seeds',type=int,nargs='*')
args=cli.parse_args()
folder=args.manifest.resolve().parent
app=(args.app or folder/(args.side+'.app')).resolve()
target=folder/args.side
target.mkdir(exist_ok=True)
survey=folder/'survey'
survey.mkdir(exist_ok=True)
items=json.loads(args.manifest.read_text())
def render(seed):
    shots=[x['camera'] for x in items if x['seed']==seed]
    if not shots: return
    file=target/f'{seed}.json'
    file.write_text(json.dumps(shots))
    env=dict(os.environ,ESTUARY_SEED=str(seed),ESTUARY_CAMERAS=str(file),ESTUARY_SURVEY=str(survey))
    env.pop('ESTUARY_AERIAL',None)
    with (target/f'{seed}.log').open('w') as stream:
        subprocess.run([app/'Contents/MacOS/Estuary','--inspect',target],env=env,stdout=stream,stderr=subprocess.STDOUT,check=True)
    assert all((target/(x['id']+'.jpg')).is_file() for x in shots)
    print(args.side,seed,len(shots),'frames',flush=True)
with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
    list(pool.map(render,args.seeds or dict.fromkeys(x['seed'] for x in items)))
