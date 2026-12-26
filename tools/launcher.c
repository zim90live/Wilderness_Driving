// Local macOS launcher for a standalone PCK using the user's existing Godot install.
#include <mach-o/dyld.h>
#include <libgen.h>
#include <limits.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>
int main(int argc, char **argv) {
    char buf[PATH_MAX], path[PATH_MAX];
    uint32_t len=sizeof(buf);
    if (_NSGetExecutablePath(buf,&len)!=0) return 1;
    if (snprintf(path,sizeof(path),"%s/../Resources/Sable.pck",dirname(buf))>=PATH_MAX) return 2;
    const char *engine="/Applications/Godot.app/Contents/MacOS/Godot";
    if (argc==2 && !strcmp(argv[1],"--smoke")) {
        execl(engine,engine,"--main-pack",path,"--audio-driver","Dummy","--log-file","/tmp/wd-pack-smoke.log","--quit-after","150",NULL);
    } else {
        execl(engine,engine,"--main-pack",path,NULL);
    }
    perror("Could not launch Godot");
    return 1;
}
