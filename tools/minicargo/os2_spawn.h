/*
 * minicargo - OS/2 (kLIBC) support
 *
 * tools/minicargo/os2_spawn.h
 * - Minimal posix_spawn() replacement for OS/2.
 *
 * kLIBC has no (reliable) <spawn.h>, and fork() is slow and risky in a
 * multi-threaded process. Instead the requested file actions are applied
 * to the *parent's* descriptors, the child is started with
 * spawnvpe(P_NOWAIT, ...) (which inherits them), and the parent's
 * descriptors are restored afterwards.
 *
 * This is only safe when the caller serialises calls (minicargo already
 * holds `s_chdir_mutex` around posix_spawn()).
 */
#pragma once

#include <process.h>    // spawnvpe, P_NOWAIT
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <sys/types.h>
#include <string>
#include <vector>

namespace os2_spawn {

enum class ActType { Open, Dup2, Close };

struct Action {
    ActType     type;
    int         fd;     // Open/Close: target fd. Dup2: source fd
    int         newfd;  // Dup2: target fd
    std::string path;
    int         oflag;
    mode_t      mode;
};

struct FileActions {
    std::vector<Action> acts;
};

struct Attr { int dummy; };

static inline int fa_init(FileActions* fa) { fa->acts.clear(); return 0; }
static inline int fa_destroy(FileActions* fa) { fa->acts.clear(); return 0; }
static inline int fa_addopen(FileActions* fa, int fd, const char* path, int oflag, mode_t mode) {
    fa->acts.push_back(Action { ActType::Open, fd, -1, path, oflag, mode });
    return 0;
}
static inline int fa_adddup2(FileActions* fa, int fd, int newfd) {
    fa->acts.push_back(Action { ActType::Dup2, fd, newfd, std::string(), 0, 0 });
    return 0;
}
static inline int fa_addclose(FileActions* fa, int fd) {
    fa->acts.push_back(Action { ActType::Close, fd, -1, std::string(), 0, 0 });
    return 0;
}

static inline int do_spawn(pid_t* pid, const char* path, const FileActions* fa, const Attr* /*attr*/,
        char* const argv[], char* const envp[])
{
    struct Saved { int fd; int copy; };
    std::vector<Saved> saved;
    int err = 0;

    auto save_fd = [&](int fd) {
        for(const auto& s : saved)
            if(s.fd == fd)
                return;
        int copy = dup(fd);     // -1 if `fd` was not open
        if(copy >= 0)
            fcntl(copy, F_SETFD, FD_CLOEXEC);   // never leak the backup into the child
        saved.push_back(Saved { fd, copy });
    };

    if(fa)
    {
        for(const auto& a : fa->acts)
        {
            switch(a.type)
            {
            case ActType::Open: {
                save_fd(a.fd);
                int nfd = open(a.path.c_str(), a.oflag, a.mode);
                if(nfd < 0) { err = errno; break; }
                if(nfd != a.fd) {
                    if(dup2(nfd, a.fd) < 0) { err = errno; close(nfd); break; }
                    close(nfd);
                }
                fcntl(a.fd, F_SETFD, 0);    // must be inherited
                break; }
            case ActType::Dup2:
                save_fd(a.newfd);
                if(dup2(a.fd, a.newfd) < 0) { err = errno; break; }
                fcntl(a.newfd, F_SETFD, 0);
                break;
            case ActType::Close:
                save_fd(a.fd);
                close(a.fd);
                break;
            }
            if(err)
                break;
        }
    }

    int child = -1;
    if(!err)
    {
        child = spawnvpe(P_NOWAIT, path, (char* const*)argv, (char* const*)envp);
        if(child < 0)
            err = errno;
    }

    // Restore the parent's descriptors (reverse order)
    for(auto it = saved.rbegin(); it != saved.rend(); ++it)
    {
        if(it->copy >= 0) {
            dup2(it->copy, it->fd);
            close(it->copy);
        }
        else {
            close(it->fd);
        }
    }

    if(err) {
        errno = err;
        return err;
    }
    if(pid)
        *pid = child;
    return 0;
}

}   // namespace os2_spawn

#define posix_spawn_file_actions_t          ::os2_spawn::FileActions
#define posix_spawnattr_t                   ::os2_spawn::Attr
#define posix_spawn_file_actions_init       ::os2_spawn::fa_init
#define posix_spawn_file_actions_destroy    ::os2_spawn::fa_destroy
#define posix_spawn_file_actions_addopen    ::os2_spawn::fa_addopen
#define posix_spawn_file_actions_adddup2    ::os2_spawn::fa_adddup2
#define posix_spawn_file_actions_addclose   ::os2_spawn::fa_addclose
#define posix_spawn                         ::os2_spawn::do_spawn
