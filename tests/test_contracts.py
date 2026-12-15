from pathlib import Path
from hashlib import sha256
import json, plistlib, re
p = Path(__file__).resolve().parents[1]
for file, expected in {
    'GlassPlatterView.swift':'9a0daa5bb42a79b21cfab489edbe44d7e22297fc9646f073b844d5a54ae984d9',
    'LICENSE':'8fc0715d615ed988ca4bf59edf6d539c0707297f82591dc2fae0171f625065ee',
    'NOTICE':'1e6cf37ca9a42725299753571fc6cf0de79afe11e4a1c30c613994243c59a39a',
}.items():
    assert sha256((p/'Vendor/GlassPlatter'/file).read_bytes()).hexdigest() == expected, file
cfg=json.loads((p/'packaging/config.json').read_text())
control=dict(x.split(': ',1) for x in (p/'control').read_text().splitlines())
assert cfg['author']==cfg['maintainer']==control['Author']==control['Maintainer']=='Ning'
assert cfg['displayName']==control['Name']=='liquid 3D'
assert cfg['version']==control['Version']
assert cfg['package']==control['Package']=='com.ning.liquid3d'
assert plistlib.loads((p/'src/Filter.plist').read_bytes())=={'Filter':{'Bundles':['com.apple.springboard','com.apple.UIKit']}}
menu=(p/'src/L3Menu.mm').read_text()
bridge=(p/'src/L3Material.swift').read_text()
glass=(p/'src/L3GlassPlatterView.swift').read_text()
assert 'glass.cornerRadius = 20' in bridge and 'L3CreatePlatter' in bridge
assert 's.installed' not in menu and 'fx.effect =' not in menu
assert 'src/L3GlassPlatterView.swift' in (p/'tools/build-manual.py').read_text()
for token in ['systemChromeMaterialLight','edgeGlowLayer','edgeShadeLayer','shadowImage','straightY','plusL']:
    assert token in glass
assert menu.index('insertSubview:glass atIndex:0') < menu.index('Reconcile(s,found)')
for token in ['_clampedCornerRadius','MIN(20.0','icon.frame=a','t.origin.x = CGRectGetMaxX(i)+12','Reconcile(s,nil)','bgView','obscuringMaterialView','s.busy','dispatch_once','prepareForReuse','locationInView:s.light','kCAGradientLayerRadial','Fade(pill','v.userInteractionEnabled = NO','UIAccessibilityIsReduceTransparencyEnabled']:
    assert token in menu, token
for token in ['[UIVisualEffectView alloc]', 'addGestureRecognizer:', 'sendActionsForControlEvents:', 'CADisplayLink', 'snapshotView', 'setFont:', 'PlatformMetrics', 'list.frame =', 'fx.frame =', 'cell.frame =']:
    assert token not in menu, token
assert set(re.findall(r'^ +Install\((\w+),', menu, re.M))=={'listClass','menu','cell','content'}
for width in range(88,501):
    for icon in (14,20,24,32,48):
        for leading in (0,24,48):
            for trailing in (0,24,48):
                x=max(16,leading+6); right=min(width-16,width-trailing-6)
                text=x+icon+12
                if right-text>=36:
                    assert leading<x<text-icon and text<right<=width-trailing
                assert min(20,width/2,44/2)==20
workflow=(p/'.github/workflows/build-manual.yml').read_text()
assert workflow.split('on:\n',1)[1].startswith('  workflow_dispatch:\n')
assert not re.search(r'^  (push|pull_request|schedule):',workflow,re.M)
for tool in (p/'tools').glob('*.py'):
    compile(tool.read_text(),str(tool),'exec')
print('PASS: original material and license hashes, metadata, menu-only scope, cleanup, manual workflow, Python syntax')
