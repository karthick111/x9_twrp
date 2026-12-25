// Host test for the same focus logic compiled into pages.cpp.
#include <assert.h>
#include <string.h>
enum {KEY_F13=183,KEY_F14,KEY_F15,KEY_F16,KEY_F17};
enum {TOUCH_START,TOUCH_RELEASE};
int fills, unlocks;
int gr_fb_width(){return 1280;}
int gr_fb_height(){return 720;}
void gr_color(int,int,int,int){}
void gr_fill(int,int,int,int){++fills;}
void gui_forceRender(){}
void gui_changeOverlay(const char*){++unlocks;}
struct Widget {
    int x,y,clicks=0;
    bool visible=true;
    bool isConditionTrue(){return visible;}
    void GetActionPos(int&a,int&b,int&w,int&h){a=x;b=y;w=540;h=84;}
    int NotifyTouch(int t,int,int){if(t==TOUCH_RELEASE)++clicks;return 0;}
    bool x9Move(int row){return row>=0 && row<4;}
    bool x9Bounds(int&r,int&a,int&b,int&w,int&h){
        GetActionPos(a,b,w,h);b+=r*h;return x9Move(r);
    }
};
struct Page {
    struct X9Target {
        Widget *object,*action,*list;
        mutable int row;
        bool bounds(int&,int&,int&,int&) const;
    };
    struct {
        X9Target items[8];
        int count=0;
        int size(){return count;}
        X9Target& operator[](int i){return items[i];}
        void push_back(X9Target t){items[count++]=t;}
    } x9Targets;
    struct Name {
        const char* value;
        bool operator==(const char* s){return strcmp(value,s)==0;}
    } mName{"main2"};
    bool x9Active=true;
    int x9Index=-1,x9Painted=-1,x9Row=-1;
    void x9Draw();
    void x9Navigate(int);
};
#include "x9_focus.inc"
int main(){
    Widget buttons[8]{};
    Page p;
    for(int i=0;i<8;++i){
        Widget* w=&buttons[i];
        w->x=64+608*(i%2);w->y=158+130*(i/2);
        p.x9Targets.push_back({w,w,nullptr,0});
    }
    p.x9Navigate(KEY_F17);
    assert(!buttons[0].clicks);
    p.x9Draw();
    assert(fills==5 && p.x9Painted==0);
    auto move=[&](int key,int index){
        p.x9Navigate(key);p.x9Draw();assert(p.x9Painted==index);
    };
    move(KEY_F16,1);move(KEY_F14,3);move(KEY_F15,2);move(KEY_F13,0);
    move(KEY_F14,2);move(KEY_F14,4);move(KEY_F14,6);move(KEY_F16,7);
    move(KEY_F14,7);
    buttons[7].visible=false;
    p.x9Navigate(KEY_F17);assert(!buttons[7].clicks);
    p.x9Draw();p.x9Navigate(KEY_F17);assert(buttons[0].clicks==1);
    p.x9Targets[0].list=&buttons[0];
    p.x9Draw();move(KEY_F14,0);assert(p.x9Row==1);
    move(KEY_F13,0);assert(p.x9Row==0);
    p.mName.value="lock";p.x9Navigate(KEY_F17);assert(unlocks==1);
    p.x9Active=false;p.x9Draw();assert(p.x9Painted==-1);
}
