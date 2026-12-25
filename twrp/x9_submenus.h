// Runtime companion to x9_submenus.py for the X9 build 5 landscape theme.
#include <linux/fb.h>
#include <sys/stat.h>
typedef struct { char page[64]; int id,x,y,w,h,scroll; } Target;
static Target map[512], *focus;
static int count,screen,touch;
static long long lastTap;
static void start_submenus(void){
    FILE *fp=fopen("/tmp/x9-map","r");
    if(!fp)exit(5);
    while(count<512){
        Target *t=&map[count];
        if(fscanf(fp,"%63s%d%d%d%d%d%d",t->page,&t->id,&t->x,&t->y,&t->w,&t->h,&t->scroll)!=7)break;
        if(t->id<0 || t->id>=48 || t->x<0 || t->y<0 || t->x+t->w>1280 || t->y+t->h>720)exit(6);
        count++;
    }
    fclose(fp);
    if(!count)exit(7);
    CHECK(screen=open("/dev/graphics/fb0",O_RDONLY));
    CHECK(touch=open("/dev/uinput",O_WRONLY));
    CHECK(ioctl(touch,UI_SET_EVBIT,EV_KEY));
    CHECK(ioctl(touch,UI_SET_KEYBIT,BTN_TOUCH));
    CHECK(ioctl(touch,UI_SET_EVBIT,EV_ABS));
    CHECK(ioctl(touch,UI_SET_PROPBIT,INPUT_PROP_DIRECT));
    struct uinput_user_dev u={.name="X9 menu touch",.id={.bustype=BUS_VIRTUAL,.version=1}};
    int axes[]={ABS_MT_POSITION_X,ABS_MT_POSITION_Y,ABS_MT_TRACKING_ID,ABS_MT_SLOT,ABS_MT_TOUCH_MAJOR};
    int maxima[]={1279,719,65535,1,255};
    for(int i=0;i<5;i++){
        CHECK(ioctl(touch,UI_SET_ABSBIT,axes[i]));
        u.absmax[axes[i]]=maxima[i];
    }
    CHECK(write(touch,&u,sizeof u));
    CHECK(ioctl(touch,UI_DEV_CREATE));
}
static void tap(int x,int y,int dy){
    int old=out; out=touch;
    emit(EV_KEY,BTN_TOUCH,1);
    emit(EV_ABS,ABS_MT_SLOT,0);
    emit(EV_ABS,ABS_MT_TRACKING_ID,1);
    emit(EV_ABS,ABS_MT_TOUCH_MAJOR,8);
    int steps=dy?16:1;
    for(int i=0;i<=steps;i++){
        emit(EV_ABS,ABS_MT_POSITION_X,x);
        emit(EV_ABS,ABS_MT_POSITION_Y,y+dy*i/steps);
        emit(EV_SYN,SYN_REPORT,0);
        usleep(18000);
    }
    usleep(dy?65000:10000);
    emit(EV_ABS,ABS_MT_TRACKING_ID,-1);
    emit(EV_KEY,BTN_TOUCH,0);
    emit(EV_SYN,SYN_REPORT,0);
    out=old;
}
static int frame(void){
    struct fb_var_screeninfo v={0};
    if(ioctl(screen,FBIOGET_VSCREENINFO,&v)<0 || v.xres!=1280 || v.yres!=720 ||
       v.bits_per_pixel!=32 || v.yoffset>720)return -1;
    return v.yoffset;
}
static int marked(Target *t,int offset){
    if(!t || offset<0)return 0;
    int n=0;
    for(int y=0;y<5;y++){
        unsigned char p[4];
        if(pread(screen,p,4,4*((offset+t->y+y)*1280+t->x+12))==4 &&
           p[0]>225 && p[1]>212 && p[2]<110)n++;
    }
    return n>=2;
}
static void redraw_focus(void){
    // GUIFill checks its condition only during Render. A relative input
    // event causes a full redraw without switching pages or tapping.
    usleep(12000);
    position_pointer(1);
}
static int visible(Target *t,int offset){
    if(offset<0)return 0;
    unsigned char line[5120];
    for(int i=6;i<t->h-5;i+=3){
        int bytes=t->w*4;
        if(pread(screen,line,bytes,4*((offset+t->y+i)*1280+t->x))!=bytes)return 0;
        for(int j=24;j<bytes-24;j+=4)
            if(line[j]>85 || line[j+1]>85 || line[j+2]>85)return 1;
    }
    return 0;
}
static int navigate(int key){
    static char page[64],overlay[64];
    static long pos;
    static ino_t inode;
    char line[512];
    FILE *f=fopen("/tmp/recovery.log","r");
    if(!f)return 1;
    struct stat st;
    if(fstat(fileno(f),&st)<0){fclose(f);return 1;}
    if(st.st_ino!=inode || st.st_size<pos){
        inode=st.st_ino;
        pos=0;
        page[0]=overlay[0]=0;
        focus=NULL;
    }
    if(fseek(f,pos,SEEK_SET)){fclose(f);return 1;}
    while(fgets(line,sizeof line,f)){
        if(!strchr(line,'\n') && feof(f))break;
        pos=ftell(f);
        if(!strncmp(line,"I:Set page: '",13)){
            focus=NULL;
            sscanf(line,"I:Set page: '%63[^']",page);
        }else if(!strncmp(line,"I:Set overlay: '",16)){
            focus=NULL;
            overlay[0]=0;
            sscanf(line,"I:Set overlay: '%63[^']",overlay);
        }
    }
    fclose(f);
    const char *name=overlay[0]?overlay:page;
    if(key==17 || key==25 || !strcmp(name,"lock") || !strcmp(name,"main2") || !strncmp(name,"x9focus",7)){
        focus=NULL;return 0;
    }
    int offset=frame();
    if(focus && (strcmp(focus->page,name) || (key!=22 && key!=26 && key!=81 && key!=80 && !marked(focus,offset))))focus=NULL;
    if(focus && focus->scroll && (key==24 || key==16)){
        // Only scroll within the selected list pane. Never swipe horizontally.
        if(!strcmp(name,"reboot") || !strcmp(name,"advanced"))return 1;
        int lo=focus->y,hi=lo+focus->h;
        for(int i=0;i<count;i++){
            Target *t=&map[i];
            if(!t->scroll || t->x!=focus->x || strcmp(t->page,name)) continue;
            if(t->y<lo)lo=t->y;
            if(t->y+t->h>hi)hi=t->y+t->h;
        }
        int span=hi-lo-40;
        if(span>60){
            tap(focus->x+focus->w/2,key==16?hi-20:lo+20,key==16?-span:span);
            redraw_focus();
        }
        return 1;
    }
    int terminal=!strcmp(name,"terminalcommand");
    if(key==19 && focus){
        if(now()-lastTap<(terminal?190:550))return 1;
        lastTap=now();
        tap(focus->x+focus->w/2,focus->y+focus->h/2,0);
        redraw_focus();
        return 1;
    }
    if(key!=22 && key!=26 && key!=81 && key!=80 && key!=19)return 0;
    int vert=key==22 || key==26, sign=(key==22 || key==81)?-1:1;
    Target *best=NULL;
    int score=0;
    for(int i=0;i<count;i++){
        Target *t=&map[i];
        if(strcmp(t->page,name) || t==focus)continue;
        int cost=i;
        if(focus){
            int dx=t->x+t->w/2-focus->x-focus->w/2,dy=t->y+t->h/2-focus->y-focus->h/2;
            int along=sign*(vert?dy:dx);
            if(along<=0)continue;
            if(terminal && !vert && abs(dy)>30)continue;
            int across=abs(vert?dx:dy);
            if(vert && t->x<focus->x+focus->w && focus->x<t->x+t->w)across/=6;
            cost=along+3*across;
        }
        if((!best || cost<score) && (terminal || visible(t,offset))){best=t;score=cost;}
    }
    if(!best)return focus!=NULL;
    focus=best;
    send_event(EV_KEY,704+best->id,1);
    usleep(10000);
    send_event(EV_KEY,704+best->id,0);
    redraw_focus();
    fprintf(stderr,"focus %s %d\n",name,best->id);
    return 1;
}
