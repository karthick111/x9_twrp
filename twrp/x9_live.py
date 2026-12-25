"""Build a temporary X9 main menu from the running recovery's own XML."""
from pathlib import Path
import sys
import re
import xml.etree.ElementTree as ET
from x9_nav import theme
from x9_submenus import submenus,terminal_layout


def menu(s):
    original = re.search(r'<page name="main2">.*?</page>', s, re.S).group()
    buttons = re.findall(r'<button style="main_button">(.*?)</button>', original, re.S)
    assert len(buttons) == 8
    names = ['main2'] + ['x9focus%d' % i for i in range(1,8)]
    pages = []
    for i,button in enumerate(buttons):
        x, y = 96 + 912*(i%2), 264 + 216*(i//2)
        extra = ''
        for a,b,w,h in [(x,y,816,144),(x,y,816,7),(x,y+137,816,7),(x,y,7,144),(x+809,y,7,144)]:
            color = '#00CFFF38' if h==144 and w==816 else '#41F0FF'
            extra += f'<fill color="{color}"><placement x="{a}" y="{b}" w="{w}" h="{h}"/></fill>\n'
        for code,j in enumerate((i-2,i+2,i-1 if i%2 else i,i if i%2 else i+1),183):
            if 0<=j<8 and j!=i:
                extra+=f'<action><touch key="{code}"/><action function="page">{names[j]}</action></action>\n'
        action = button.split('</text>')[-1].strip()
        assert 'function="page"' in action
        extra += f'<action><touch key="187"/>{action}</action>'
        pages.append(original.replace('name="main2"',f'name="{names[i]}"',1).replace('</page>',extra+'</page>'))
    s=s.replace(original,'\n'.join(pages))
    return s


if __name__=='__main__':
    folder=Path(sys.argv[1])
    for name in ['landscape.xml','ui.xml']:
        data=theme((folder/name).read_text(encoding='utf-8'))
        if name=='landscape.xml':
            data=submenus(menu(data),folder)
        else:
            data=terminal_layout(data)
        ET.fromstring(data)
        (folder/('new-'+name)).write_bytes(data.encode())
