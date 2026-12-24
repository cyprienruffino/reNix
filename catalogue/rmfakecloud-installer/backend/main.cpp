// AppLoad backend for rmfakecloud-installer: runs the installer script
// (backend/rmfakecloud-installer) for the frontend.
//
// Switching clouds restarts xochitl, which closes this app with it: the
// switch runs as a transient systemd service of its own (systemd-run), which
// goes on once the app is gone. Its output goes to the state folder's
// last-switch.log, which the frontend shows the next time it opens.
#include "appload.h"

#include <array>
#include <cstdio>
#include <iostream>
#include <string>

#include <limits.h>
#include <unistd.h>

namespace {

// Must match ui/main.qml
constexpr int MSG_STATUS = 1;  // frontend -> backend: the status, please
constexpr int MSG_SWITCH = 2;  // "on" or "off": switch clouds
constexpr int MSG_RESTART = 3; // restart the proxy
constexpr int MSG_STATE = 100; // backend -> frontend: the script's status JSON
constexpr int MSG_ERROR = 101; // what went wrong
constexpr int MSG_LOG = 102;   // the last switch's log

const std::string LOG = "/home/root/.local/state/rmfakecloud-installer/last-switch.log";

std::string scriptPath()
{
    std::array<char, PATH_MAX> exe {};
    const ssize_t n = readlink("/proc/self/exe", exe.data(), exe.size() - 1);
    std::string dir = n > 0 ? std::string(exe.data(), n) : std::string(".");
    dir = dir.substr(0, dir.rfind('/'));
    return dir + "/rmfakecloud-installer";
}

// The command's output (and its exit status)
std::string run(const std::string &command, int *status)
{
    std::string output;
    FILE *pipe = popen((command + " 2>&1").c_str(), "r");
    if (!pipe) {
        *status = -1;
        return "can't run " + command;
    }
    std::array<char, 4096> buffer {};
    size_t n;
    while ((n = fread(buffer.data(), 1, buffer.size(), pipe)) > 0) {
        output.append(buffer.data(), n);
    }
    *status = pclose(pipe);
    return output;
}

std::string readFile(const std::string &path)
{
    std::string contents;
    if (FILE *file = fopen(path.c_str(), "r")) {
        std::array<char, 4096> buffer {};
        size_t n;
        while ((n = fread(buffer.data(), 1, buffer.size(), file)) > 0) {
            contents.append(buffer.data(), n);
        }
        fclose(file);
    }
    return contents;
}

void sendStatus(appload::Connection &appload, const std::string &script)
{
    int status = 0;
    const std::string output = run(script + " status", &status);
    if (status == 0) {
        appload.send(MSG_STATE, output);
    } else {
        appload.send(MSG_ERROR, output);
    }
}

} // namespace

int main(int argc, char *argv[])
{
    if (argc < 2) {
        std::cerr << "Usage: " << argv[0] << " <appload socket path>" << std::endl;
        return 1;
    }
    appload::Connection appload;
    if (!appload.connect(argv[1])) {
        perror("connect");
        return 1;
    }
    const std::string script = scriptPath();

    appload::Message message;
    while (appload.receive(&message)) {
        switch (message.type) {
        case appload::MSG_TERMINATE:
            return 0;
        case appload::MSG_NEW_FRONTEND:
        case MSG_STATUS:
            sendStatus(appload, script);
            appload.send(MSG_LOG, readFile(LOG));
            break;
        case MSG_SWITCH: {
            if (message.contents != "on" && message.contents != "off") {
                break;
            }
            int status = 0;
            const std::string output = run("mkdir -p " + LOG.substr(0, LOG.rfind('/')) + "; systemd-run --unit=rmfakecloud-installer-switch --collect"
                                           " -p StandardOutput=truncate:" + LOG + " -p StandardError=inherit "
                                               + script + " " + message.contents,
                                           &status);
            if (status != 0) {
                appload.send(MSG_ERROR, output);
            }
            break;
        }
        case MSG_RESTART: {
            int status = 0;
            const std::string output = run(script + " restart", &status);
            if (status != 0) {
                appload.send(MSG_ERROR, output);
            }
            sendStatus(appload, script);
            break;
        }
        default:
            break;
        }
    }
    return 0;
}
