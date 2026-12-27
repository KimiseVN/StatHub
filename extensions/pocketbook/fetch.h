/* The configuration and one reading from StatHub on the PC. */
#ifndef STATHUB_FETCH_H
#define STATHUB_FETCH_H

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifdef _WIN32 /* only for the tests on the PC */
#include <winsock2.h>
#include <ws2tcpip.h>
typedef SOCKET sock_t;
#define sock_close closesocket
#else
#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <unistd.h>
typedef int sock_t;
#define sock_close close
#endif

#define BODY_LIMIT (128 * 1024)
enum { FETCH_OK, FETCH_UNREACHABLE, FETCH_DENIED, FETCH_OFF, FETCH_BAD };

typedef struct {
    char address[64]; /* IPv4:port */
    char key[129];
    char language[8];
} config;

/* Lines of name=value. Returns 0 when there is an address and a key. */
static int config_read(const char *path, config *out)
{
    char line[256];
    FILE *file = fopen(path, "r");
    memset(out, 0, sizeof *out);
    strcpy(out->language, "vi");
    if (!file) return -1;
    while (fgets(line, sizeof line, file)) {
        char *value = strchr(line, '=');
        if (!value) continue;
        *value++ = 0;
        value[strcspn(value, "\r\n")] = 0;
        if (!strcmp(line, "address") && strlen(value) < sizeof out->address) strcpy(out->address, value);
        else if (!strcmp(line, "key") && strlen(value) < sizeof out->key) strcpy(out->key, value);
        else if (!strcmp(line, "language") && strlen(value) < sizeof out->language) strcpy(out->language, value);
    }
    fclose(file);
    return out->address[0] && out->key[0] ? 0 : -1;
}

/* Waits until the socket is ready, but not past the deadline. */
static int sock_wait(sock_t s, int writing, time_t deadline)
{
    fd_set set;
    struct timeval wait;
    long left = (long)(deadline - time(NULL));
    if (left <= 0) return -1;
    FD_ZERO(&set);
    FD_SET(s, &set);
    wait.tv_sec = left;
    wait.tv_usec = 0;
    return select((int)s + 1, writing ? NULL : &set, writing ? &set : NULL, NULL, &wait) == 1 ? 0 : -1;
}

static sock_t sock_open(const char *address, int seconds, time_t deadline)
{
    struct sockaddr_in to;
    char host[64];
    const char *colon = strrchr(address, ':');
    sock_t s;
    int failed = 0;
    socklen_t length = sizeof failed;

    memset(&to, 0, sizeof to);
    if (!colon || colon - address >= (int)sizeof host) return (sock_t)-1;
    memcpy(host, address, (size_t)(colon - address));
    host[colon - address] = 0;
    to.sin_family = AF_INET;
    to.sin_port = htons((unsigned short)atoi(colon + 1));
    if (inet_pton(AF_INET, host, &to.sin_addr) != 1) return (sock_t)-1;
    s = socket(AF_INET, SOCK_STREAM, 0);
    if (s == (sock_t)-1) return s;
#ifdef _WIN32
    { u_long on = 1; ioctlsocket(s, FIONBIO, &on); }
#else
    fcntl(s, F_SETFL, fcntl(s, F_GETFL, 0) | O_NONBLOCK);
#endif
    if (time(NULL) + seconds < deadline) deadline = time(NULL) + seconds;
    connect(s, (struct sockaddr *)&to, sizeof to);
    if (sock_wait(s, 1, deadline) || getsockopt(s, SOL_SOCKET, SO_ERROR, (void *)&failed, &length) || failed) {
        sock_close(s);
        return (sock_t)-1;
    }
    return s;
}

/* Reads /api/eink. On FETCH_OK the body, ending in 0, is in answer, which must
 * hold BODY_LIMIT bytes. HTTP/1.0 keeps the server from sending it in chunks. */
static int fetch(const config *c, char *answer)
{
    char request[512], *body;
    time_t deadline = time(NULL) + 12;
    int length, sent = 0, used = 0, status = 0;
    sock_t s = sock_open(c->address, 5, deadline);

    if (s == (sock_t)-1) return FETCH_UNREACHABLE;
    length = snprintf(request, sizeof request,
                      "GET /api/eink HTTP/1.0\r\nHost: %s\r\nAuthorization: Bearer %s\r\nConnection: close\r\n\r\n",
                      c->address, c->key);
    while (sent < length) {
        int n = sock_wait(s, 1, deadline) ? -1 : (int)send(s, request + sent, (size_t)(length - sent), 0);
        if (n <= 0) { sock_close(s); return FETCH_UNREACHABLE; }
        sent += n;
    }
    for (;;) {
        int n;
        if (used == BODY_LIMIT - 1) { sock_close(s); return FETCH_BAD; }
        n = sock_wait(s, 0, deadline) ? -1 : (int)recv(s, answer + used, (size_t)(BODY_LIMIT - 1 - used), 0);
        if (n < 0) { sock_close(s); return FETCH_UNREACHABLE; }
        if (!n) break;
        used += n;
    }
    sock_close(s);
    answer[used] = 0;
    if (sscanf(answer, "HTTP/%*d.%*d %d", &status) != 1) return FETCH_BAD;
    if (status == 401) return FETCH_DENIED;
    if (status == 404) return FETCH_OFF;
    body = strstr(answer, "\r\n\r\n");
    if (status != 200 || !body) return FETCH_BAD;
    memmove(answer, body + 4, strlen(body + 4) + 1);
    return FETCH_OK;
}

#endif
