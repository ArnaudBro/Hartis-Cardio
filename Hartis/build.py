"""Run from the checkout with the path to the exported IsiX SDK."""
from pathlib import Path
import runpy, sys
root = Path(__file__).resolve().parents[1]
if __name__ == '__main__':
    sdk = Path(sys.argv[1]).resolve(strict=True)
    assert (sdk/'IsiXPluginKit.framework').is_dir()
    build = runpy.run_path(str(root/'tools/build-isix-example-plugin.py'))['build']
    build(sdk,root/'build/Hartis', name='HartisCardio',module='HartisCardio',optimize=True,plugin=root/'Hartis')
