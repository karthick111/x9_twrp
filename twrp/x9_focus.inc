// Included by gui/pages.cpp. Focus stays on the active page and never clicks
// an arbitrary screen coordinate or starts a confirmation slider.
bool Page::X9Target::bounds(int& x, int& y, int& w, int& h) const {
    if (!object->isConditionTrue()) return false;
    if (list) {
        if (!list->x9Bounds(row, x, y, w, h)) return false;
    } else {
        action->GetActionPos(x, y, w, h);
    }
    return w >= 10 && h >= 10 && x >= 0 && y >= 0 &&
        x+w <= gr_fb_width() && y+h <= gr_fb_height();
}

void Page::x9Draw() {
    x9Painted = -1;
    if (!x9Active) return;
    int x, y, w, h;
    if (x9Index < 0 || !x9Targets[x9Index].bounds(x,y,w,h)) {
        x9Index = -1;
        for (int i=0; i<(int)x9Targets.size(); ++i) {
            if (x9Targets[i].bounds(x,y,w,h)) { x9Index=i; break; }
        }
    }
    if (x9Index < 0) return;
    gr_color(0,210,255,50);
    gr_fill(x,y,w,h);
    gr_color(65,240,255,255);
    gr_fill(x,y,w,4);
    gr_fill(x,y+h-4,w,4);
    gr_fill(x,y,4,h);
    gr_fill(x+w-4,y,4,h);
    x9Painted=x9Index;
    x9Row=x9Targets[x9Index].row;
}

void Page::x9Navigate(int key) {
    if (!x9Active) return;
    if (mName=="lock") {
        if (key==KEY_F17) gui_changeOverlay("");
        return;
    }
    int x,y,w,h;
    if (x9Index<0 || x9Painted!=x9Index) return;
    X9Target& current=x9Targets[x9Index];
    if (current.row!=x9Row || !current.bounds(x,y,w,h)) {
        gui_forceRender();
        return;
    }
    if (key==KEY_F17) {
        x9Painted=-1;
        int cx=x+w/2, cy=y+h/2;
        if (current.action->NotifyTouch(TOUCH_START,cx,cy)==0)
            current.action->NotifyTouch(TOUCH_RELEASE,cx,cy);
        gui_forceRender();
        return;
    }
    bool vertical=key==KEY_F13 || key==KEY_F14;
    int sign=(key==KEY_F13 || key==KEY_F15)?-1:1;
    if (vertical && current.list && current.list->x9Move(current.row+sign)) {
        current.row+=sign;
        gui_forceRender();
        return;
    }
    int best=-1, score=0;
    for (int i=0;i<(int)x9Targets.size();++i) {
        int a,b,c,d;
        if (!x9Targets[i].bounds(a,b,c,d)) continue;
        int dx=a+c/2-x-w/2, dy=b+d/2-y-h/2;
        int along=sign*(vertical?dy:dx), across=vertical?dx:dy;
        if (along<=0) continue;
        int cost=along+3*(across<0?-across:across);
        if (best<0 || cost<score) {best=i;score=cost;}
    }
    if (best>=0) { x9Index=best; gui_forceRender(); }
}
