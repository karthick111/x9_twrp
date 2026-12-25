"""Apply once to a clean TeamWin android-11 checkout before building the X9."""
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET


def once(s, old, new):
    if s.count(old) != 1:
        raise ValueError(f"Unexpected TWRP revision at {old!r}")
    return s.replace(old, new)


# 1920x1200 artwork on a 1280x720 HDMI output. TWRP takes offsets in
# framebuffer pixels, while the resolution below is in theme coordinates.
CANVAS = (2000, 1250)
INSET = (26, 14)


def theme(s):
    def strip(match):
        text = match.group()
        remove = ('%navbar_btn_y%', '%navbar_y%', 'tw_navbar_button_position', 'tw_samsung_navbar')
        return "" if any(k in text for k in remove) else text
    result = re.sub(r'<(button|fill|object|checkbox)\b[^>]*(?<!/)>(?:(?!</\1>).)*</\1>', strip, s, flags=re.S)
    result = re.sub(r'<action>\s*<touch key="power"\s*/>\s*<action function="togglebacklight"\s*/>\s*</action>', '',result)
    result = re.sub(r'<page name="lock">.*?</page>', '', result, flags=re.S)
    if '<resolution ' in result:
        result=once(result, '<resolution width="1920" height="1200"/>',
                    f'<resolution width="{CANVAS[0]}" height="{CANVAS[1]}"/>')
        result=once(result,'<variables>',f'''<variables>
        <variable name="tw_x_offset" value="{INSET[0]}"/>
        <variable name="tw_y_offset" value="{INSET[1]}"/>''')
    if '%navbar_btn_y%' in result or result == s:
        raise ValueError('Unrecognized navigation bar layout')
    before, after = ET.fromstring(s), ET.fromstring(result)
    if [p.get('name') for p in before.findall('.//page') if p.get('name')!='lock'] != [p.get('name') for p in after.findall('.//page')]:
        raise ValueError('Page count changed')
    if before.find('.//page[@name="main2"]') is not None:
        if len(after.findall('.//page[@name="main2"]/button')) != 8 or 'togglebacklight' in result:
            raise ValueError('Unexpected X9 home or lock page')
    return result


def apply(root):
    gui = root/'gui'
    changes = {}
    for name in ['landscape_hdpi/ui.xml', 'common/landscape.xml']:
        path = gui/'theme'/name
        changes[path] = theme(path.read_text())
    path = root/'minuitwrp/events.cpp'
    changes[path] = once(path.read_text(), 'if (!vk_modify(&evs[n], ev))', '''
                    // FE01 NEC frames from this board carry the press state in byte 3.
                    if (ev->type == EV_MSC && ev->code == MSC_SCAN &&
                        !strcmp(evs[n].deviceName,"sunxi-ir") &&
                        (ev->value & 0x00ffff00) == 0x00fe0100 &&
                        (unsigned(ev->value) >> 24) <= 1) {
                        int code;
                        switch (ev->value & 255) {
                            case 22: code=KEY_F13; break;
                            case 26: code=KEY_F14; break;
                            case 81: code=KEY_F15; break;
                            case 80: code=KEY_F16; break;
                            case 19: code=KEY_F17; break;
                            case 25: code=KEY_BACK; break;
                            case 17: code=KEY_HOMEPAGE; break;
                            default: return -1;
                        }
                        ev->type=EV_KEY;
                        ev->code=code;
                        ev->value >>= 24;
                        return 0;
                    }
                    if (!vk_modify(&evs[n], ev))''')
    path = gui/'gui.cpp'
    changes[path] = once(path.read_text(), 'case EV_KEY:\n\t\tprocess_EV_KEY(ev);', '''case EV_KEY:
        if (ev.code>=KEY_F13 && ev.code<=KEY_F17) {
            if (ev.value==1) PageManager::NotifyKey(ev.code,true);
            break;
        }
        process_EV_KEY(ev);''')
    path = gui/'objects.hpp'
    changes[path] = once(path.read_text(), 'virtual ~GUIScrollList();', '''virtual ~GUIScrollList();
    bool x9Move(int row) {
        if (row<0 || (size_t)row>=GetItemCount() || actualItemHeight<=0 ||
            GetDisplayItemCount()<1) return false;
        SetVisibleListLocation(row);
        return true;
    }
    bool x9Bounds(int& row,int& x,int& y,int& w,int& h) {
        int count=(int)GetItemCount();
        if (count<=0 || actualItemHeight<=0 || GetDisplayItemCount()<1) return false;
        if (row<firstDisplayedItem || row>=count) row=firstDisplayedItem;
        if (row<0 || row>=count) return false;
        x=mRenderX; w=mRenderW; h=actualItemHeight;
        int top=mRenderY+mHeaderH;
        y=top+(row-firstDisplayedItem)*h+y_offset;
        if (y<top) { h-=top-y; y=top; }
        if (y+h>mRenderY+mRenderH) h=mRenderY+mRenderH-y;
        return h>0;
    }''')
    path = gui/'pages.hpp'
    changes[path] = once(path.read_text(), 'class ActionObject;', 'class ActionObject;\nclass GUIScrollList;')
    changes[path] = once(changes[path], 'ActionObject* mTouchStart;', '''ActionObject* mTouchStart;
    struct X9Target {
        GUIObject* object;
        ActionObject* action;
        GUIScrollList* list;
        mutable int row;
        bool bounds(int&,int&,int&,int&) const;
    };
    std::vector<X9Target> x9Targets;
    int x9Index=-1, x9Painted=-1, x9Row=-1;
    bool x9Active=false;
    void x9Draw();
    void x9Navigate(int);''')
    path = gui/'pages.cpp'
    s = path.read_text()
    for kind in ['Button', 'Checkbox', 'ListBox', 'FileSelector', 'PartitionList']:
        marker = f'GUI{kind}* element = new GUI{kind}(child);'
        ptr = 'NULL' if kind in ('Button','Checkbox') else 'element'
        s = once(s, marker, marker + '\n            x9Targets.push_back({element,element,'+ptr+',0});')
    s = once(s, 'int Page::Render(void)', '#include <linux/input.h>\n#include "x9_focus.inc"\n\nint Page::Render(void)')
    s = once(s, 'return 0;\n}\n\nint Page::Update(void)', 'x9Draw();\n    return 0;\n}\n\nint Page::Update(void)')
    s = once(s, 'return retCode;\n}\n\nint Page::NotifyTouch', 'return x9Active && x9Painted>=0 && retCode==1 ? 2 : retCode;\n}\n\nint Page::NotifyTouch')
    for marker, body in [('void Page::SetPageFocus(int inFocus)', '''
    x9Active=inFocus!=0;
    x9Index=x9Painted=-1;
    for (auto& target : x9Targets) target.row=0;'''),
                         ('int Page::NotifyKey(int key, bool down)', '''
    if (key>=KEY_F13 && key<=KEY_F17) {
        if (down) x9Navigate(key);
        return 0;
    }''')]:
        s=once(s,marker+'\n{',marker+'\n{'+body)
    changes[path]=s
    changes[gui/'x9_focus.inc']=Path(__file__).with_name('x9_focus.inc').read_text()
    for path, content in changes.items():
        path.write_bytes(content.encode())


if __name__ == '__main__':
    apply(Path(sys.argv[1]))
