"""Import the Dec 23 sprite set (ALIGNMENT PP-S61) into game sheets.

Each snapped sheet is a 4x4 grid: row 1 idle, row 2 walk, row 3 attack, row 4 hit (2) then victory (2), all drawn
three-quarter facing down-right. The game sheet keeps that one direction as "s" and mirrors it for the west side.
Usage: python3 tools/hd2d/import_sprite_set.py <snapped dir> <name> [<name> ...]
Writes assets/sprites/set_v1/<name>.png and .json.
"""
import json, os, shutil, sys
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'sprites', 'set_v1')

def one(src_dir, name):
    src = os.path.join(src_dir, f'{name}-a.png')
    im = Image.open(src).convert('RGBA')
    c = im.width // 4
    frames, anims = [], {}
    def add(anim, row, cols, fps, loop):
        idx = []
        for i, col in enumerate(cols):
            frames.append({'anim': anim, 'i': i, 'x': col * c, 'y': row * c, 'w': c, 'h': c})
            idx.append(len(frames) - 1)
        anims[anim] = {'row': row, 'frames': idx, 'count': len(idx), 'fps': fps, 'loop': loop}
    add('idle_s', 0, [0, 1, 2, 3], 5, True)
    add('walk_s', 1, [0, 1, 2, 3], 8, True)
    add('run_s', 1, [0, 1, 2, 3], 12, True)
    add('attack_s', 2, [0, 1, 2, 3], 10, False)
    add('hit_s', 3, [0, 1], 8, False)
    add('victory_s', 3, [2, 3], 4, True)
    os.makedirs(OUT, exist_ok=True)
    im.save(os.path.join(OUT, f'{name}.png'))
    d = {'image': f'{name}.png', 'cell': [c, c], 'anchor': [c // 2, c - 2], 'columns': 4, 'rows': 4,
         'directions': ['s'], 'mirror': {'w': 's', 'sw': 's', 'nw': 's'}, 'frames': frames, 'anims': anims,
         'made_by': 'tools/hd2d/import_sprite_set.py (Dec 23 sprite set v1, PP-S61)'}
    json.dump(d, open(os.path.join(OUT, f'{name}.json'), 'w'), indent=1)

if __name__ == '__main__':
    for n in sys.argv[2:]:
        one(sys.argv[1], n)
        print('imported', n)
