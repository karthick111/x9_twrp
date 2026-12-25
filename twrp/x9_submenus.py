"""Build 5 only. Map the 1920x1200 landscape theme onto its 1280x720 display."""
import re
import xml.etree.ElementTree as ET
from x9_nav import CANVAS, INSET


def terminal_layout(s):
    # Keep letters and symbols on a single grid, including the blank key after L.
    def align(match):
        row = ET.fromstring(match.group())
        if row.get('key02') != '80:' or row.get('key12') != '80:':
            return match.group()
        row.attrib.pop('key02')
        for i in range(3,12):
            for prefix in ('key','long'):
                k=f'{prefix}{i:02}'
                if k in row.attrib:
                    row.set(f'{prefix}{i-1:02}',row.attrib.pop(k))
        row.set('key11','160:')
        row.set('key12',row.attrib.pop('key13'))
        return ET.tostring(row,encoding='unicode')
    start=s.index('<template name="keyboardterminaltemplate">')
    end=s.index('</template>',start)
    return s[:start]+re.sub(r'<row2\b[^>]+/>',align,s[start:end])+s[end:]


def keyboard():
    # Native key widths in twres/ui.xml. The first slot of row 3 is empty.
    widths=[[160]*12,[160]*12,[160,240]+[160]*7+[240,160],[160,240,160,800,160,240,160]]
    for j,row in enumerate(widths):
        assert sum(row)==1920
        x=0
        for i,w in enumerate(row):
            if (j,i)!=(2,0):
                yield ((x+7)*560/1920,(592+j*128+7)*315/1200,(w-14)*560/1920,114*315/1200,0)
            x+=w


def targets():
    def rows(x,y,w,count,step=19.25):
        return [(x,y+i*step,w,step-1,1) for i in range(count)]
    def box(x,y,w=105,h=37):
        return (x,y,w,h,0)
    def buttons(*indices):
        return [box(28+133*i,239) for i in indices]
    tabs=[box(i*112+2,51,108,17) for i in range(5)]
    sort=[box(441,y,105,25) for y in (63,101,139)]
    storage=box(441,252,105,25)
    pages={
        'terminalcommand':list(keyboard()),
        'mount':rows(14,76,519,6)+buttons(2),
        'settings':tabs+rows(14,82,248,9,18.82)+buttons(3),
        'settings_timezone':tabs+rows(14,95,245,9)+[box(287+i*68,101,63,21) for i in range(4)]+[box(287,126,240,19)]+buttons(3),
        'settings_screen':tabs+[box(14,82,244,19)],
        'settings_vibration':tabs,
        'settings_language':tabs+rows(14,95,245,9)+buttons(3),
        'advanced':[box(28,y,238) for y in (70,126,183,239)]+rows(280,66,250,8,25.35),
        'reboot':rows(14,66,520,7,25.35),
        'install':rows(14,76,110,10)+rows(147,76,270,10)+sort+[box(441,214,105,25),storage],
        'backup':[box(14,63,259,25)]+rows(14,113,248,6)+[box(287,63,258,25)]+
                 [box(287,y,254,18) for y in (113,132,151)]+buttons(0,1),
        'restore_select':[box(14,63,531,25)]+rows(14,113,248,6)+[box(287,113,254,18)]+buttons(1),
        'wipe':buttons(0,1),
        'advancedwipe':rows(14,76,519,7)+[box(28,239,238)],
        'select_storage':rows(154,101,253,4)+[box(350,202,106,30)],
        'partitionoptions':buttons(0,1,2),
        'copylog':[box(8,y,250,20) for y in (88,113)],
        'sideload':[box(14,y,250,18) for y in (63,82)],
    }
    for name in ['restore','restore_force','filemanagerlist','choosedestinationfolder','repackselect']:
        pages[name]=rows(14,76,405,10)+sort+[storage]
    return pages


def submenus(xml,folder):
    records=[]
    for page,controls in targets().items():
        assert len(controls)<=48
        actions=[]
        var='x9focus_'+page
        for i,(left,top,width,height,scroll) in enumerate(controls):
            x,y,w,h=[round(z) for z in (left*1920/560,top*1200/315,width*1920/560,height*1200/315)]
            px=INSET[0]+x*1280//CANVAS[0]
            py=INSET[1]+y*720//CANVAS[1]
            pw=w*1280//CANVAS[0]
            ph=h*720//CANVAS[1]
            assert px>=INSET[0] and py>=INSET[1] and px+pw<=1280-INSET[0]+1 and py+ph<=720-INSET[1]+1
            records.append(f'{page} {i} {px} {py} {pw} {ph} {scroll}')
            actions.append(f'<action><touch key="{704+i}"/><action function="set">{var}={i+1}</action></action>')
            for a,b,c,d,color in [(x,y,w,h,'#00CFFF38'),(x,y,w,6,'#41F0FF'),(x,y+h-6,w,6,'#41F0FF'),
                                   (x,y,5,h,'#41F0FF'),(x+w-5,y,5,h,'#41F0FF')]:
                actions.append(f'<fill color="{color}"><condition var1="{var}" var2="{i+1}"/><placement x="{a}" y="{b}" w="{c}" h="{d}"/></fill>')
        marker=f'<page name="{page}">'
        assert xml.count(marker)==1,page
        pos=xml.index('</page>',xml.index(marker))
        xml=xml[:pos]+'\n'.join(actions)+xml[pos:]
    (folder/'x9-map').write_bytes(('\n'.join(records)+'\n').encode())
    return xml
