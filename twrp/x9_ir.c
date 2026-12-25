// X9 TWRP RAM-only mouse. Run without arguments for movement only.
#include <linux/uinput.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <string.h>
#include <poll.h>
#include <time.h>
static int out;
#define CHECK(x) do { if ((x)<0) { perror(#x); exit(1); } } while(0)
static void emit(int type,int code,int value) {
    struct input_event e={.type=type,.code=code,.value=value};
    if(write(out,&e,sizeof e)!=sizeof e) exit(2);
}
static void send_event(int type,int code,int value) {
    emit(type,code,value);
    emit(EV_SYN,SYN_REPORT,0);
}
// Build 5 clamps relative movement at (1280,720), just outside the
// framebuffer. TWRP still receives the redraw events used by GUIFill.
static void position_pointer(int nav) {
    send_event(EV_REL,REL_X,1280);
    send_event(EV_REL,REL_Y,720);
    if(!nav){
        // The X9 theme uses a 2.5x mouse speed multiplier.
        send_event(EV_REL,REL_X,-256);
        send_event(EV_REL,REL_Y,-144);
    }
}
static long long now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC,&t);
    return t.tv_sec*1000LL+t.tv_nsec/1000000;
}
static int cursor_ready(void) {
    FILE *log=fopen("/tmp/recovery.log","r");
    if(!log)return 0;
    char line[512];
    int found=0;
    while(fgets(line,sizeof line,log)){
        if(strstr(line,"Found mouse 'X9 IR Mouse'")){found=1;break;}
    }
    fclose(log);
    return found;
}
#include "x9_submenus.h"
static void remote_key(int key,int nav){
    if(nav && navigate(key))return;
    int k;
    switch(key){
        case 22:k=KEY_F13;break;
        case 26:k=KEY_F14;break;
        case 81:k=KEY_F15;break;
        case 80:k=KEY_F16;break;
        case 19:k=KEY_F17;break;
        case 25:k=KEY_BACK;break;
        case 17:k=KEY_HOMEPAGE;break;
        default:return;
    }
    send_event(EV_KEY,k,1);
    usleep(10000);
    send_event(EV_KEY,k,0);
}
int main(int argc,char **argv) {
    int clicks=argc==2 && !strcmp(argv[1],"--click");
    int nav=argc==2 && !strcmp(argv[1],"--nav");
    int navigation_enabled=nav;
    if(nav) clicks=1;
    int fd=-1;
    for(int i=0;i<32;i++){
        char path[64],name[128]={0};
        snprintf(path,sizeof path,"/dev/input/event%d",i);
        fd=open(path,O_RDONLY|O_NONBLOCK);
        if(fd<0) continue;
        if(ioctl(fd,EVIOCGNAME(sizeof name),name)>=0 && !strcmp(name,"sunxi-ir")) break;
        close(fd); fd=-1;
    }
    if(fd<0) return 3;
    CHECK(out=open("/dev/uinput",O_WRONLY));
    CHECK(ioctl(out,UI_SET_EVBIT,EV_KEY));
    CHECK(ioctl(out,UI_SET_KEYBIT,BTN_LEFT));
    CHECK(ioctl(out,UI_SET_KEYBIT,BTN_RIGHT));
    CHECK(ioctl(out,UI_SET_KEYBIT,KEY_BACK));
    if(navigation_enabled){
        start_submenus();
        for(int k=704;k<752;k++) CHECK(ioctl(out,UI_SET_KEYBIT,k));
        CHECK(ioctl(out,UI_SET_KEYBIT,KEY_HOMEPAGE));
        for(int k=KEY_F13;k<=KEY_F17;++k) CHECK(ioctl(out,UI_SET_KEYBIT,k));
    }
    CHECK(ioctl(out,UI_SET_EVBIT,EV_REL));
    CHECK(ioctl(out,UI_SET_RELBIT,REL_X));
    CHECK(ioctl(out,UI_SET_RELBIT,REL_Y));
    struct uinput_user_dev u={.name="X9 IR Mouse",.id={.bustype=BUS_VIRTUAL,.version=1}};
    CHECK(write(out,&u,sizeof u));
    CHECK(ioctl(out,UI_DEV_CREATE));
    fprintf(stderr,"ready clicks=%d\n",clicks);
    struct pollfd p={.fd=fd,.events=POLLIN};
    int held=-1,steps=0,drag=0;
    long long toggle_after=0, park_at=now()+500, park_until=now()+120000;
    int detected=0;
    long long start=0,next=0;
    for(;;){
        if(nav && now()>=park_at && now()<park_until){
            if(!detected && cursor_ready()){
                detected=1;
                park_until=now()+3500;
            }
            if(detected)position_pointer(1);
            park_at=now()+650;
        }
        int ready=poll(&p,1,held>=0?10:(nav && now()<park_until?150:-1));
        CHECK(ready);
        if(ready){
            struct input_event e;
            if(read(fd,&e,sizeof e)!=sizeof e) return 4;
            if(e.type!=EV_MSC || e.code!=MSC_SCAN || (e.value&0x00ffff00)!=0xfe0100) continue;
            int key=e.value&255, state=(unsigned)e.value>>24;
            if(state==0){ if(key==held) held=-1; continue; }
            if(state!=1 || key==held) continue;
            start=next=now(); steps=0; held=key;
            if(navigation_enabled && key==0 && start>=toggle_after){
                if(drag) send_event(EV_KEY,BTN_LEFT,0);
                drag=0;
                nav=!nav;
                focus=NULL;
                position_pointer(nav);
                toggle_after=start+350;
                fprintf(stderr,"nav=%d\n",nav);
                continue;
            }
            if(nav || (navigation_enabled && key==17)){
                if(nav && !detected)position_pointer(1);
                next=start+400;
                remote_key(key,nav);
                continue;
            }
            // FE01 Mouse (0) or Menu (76) toggles a latched left button.
            if(clicks && ((!navigation_enabled && key==0) || key==76) && start>=toggle_after){
                drag=!drag;
                send_event(EV_KEY,BTN_LEFT,drag);
                toggle_after=start+700;
                fprintf(stderr,"drag=%d\n",drag);
            } else if(clicks && drag && (key==19 || key==25)){
                send_event(EV_KEY,BTN_LEFT,0);
                drag=0;
                fprintf(stderr,"drag=0\n");
            } else if(clicks && (key==19 || key==25)){
                int btn=key==19?BTN_LEFT:KEY_BACK;
                send_event(EV_KEY,btn,1);
                usleep(65000);
                send_event(EV_KEY,btn,0);
            }
        }
        if(held<0 || now()<next || now()-start>2500) continue;
        if(nav){
            // Never repeat OK, Back, Home or gestures, even on a lost key-up.
            if(held==22 || held==26 || held==81 || held==80){
                next=now()+130;
                remote_key(held,1);
            }
            continue;
        }
        int delta=steps<5?10:20;
        if(held==22 || held==26) send_event(EV_REL,REL_Y,held==22?-delta:delta);
        if(held==81 || held==80) send_event(EV_REL,REL_X,held==81?-delta:delta);
        next=now()+(steps++?45:350);
    }
}
