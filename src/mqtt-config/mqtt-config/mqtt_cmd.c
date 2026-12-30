#include "mqtt_cmd.h"
#include "mqtt-config.h"

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/wait.h>

#define MQTT_CMD_MAX_ARGS 16
#define MQTT_CMD_MAX_ARG  256

extern int debug;

int mqtt_safe_token(const char *s)
{
    size_t i, n;

    if (s == NULL || s[0] == '\0') {
        return 0;
    }
    n = strlen(s);
    if (n >= MAX_KEY_LENGTH) {
        return 0;
    }
    for (i = 0; i < n; i++) {
        unsigned char c = (unsigned char) s[i];
        if (!(isalnum(c) || c == '_')) {
            return 0;
        }
    }
    return 1;
}

int mqtt_safe_value(const char *s)
{
    size_t i, n;

    if (s == NULL) {
        return 0;
    }
    n = strlen(s);
    if (n >= MAX_VALUE_LENGTH) {
        return 0;
    }
    for (i = 0; i < n; i++) {
        unsigned char c = (unsigned char) s[i];
        if (c < 0x20 || c == 0x7f) {
            return 0;
        }
        switch (c) {
            case ';': case '`': case '$': case '|': case '&':
            case '<': case '>': case '(': case ')': case '{':
            case '}': case '\'': case '"': case '\\': case '\n':
            case '\r':
                return 0;
            default:
                break;
        }
    }
    return 1;
}

static int mqtt_exec_argv(char *const argv[])
{
    pid_t pid;
    int status;

    if (argv == NULL || argv[0] == NULL) {
        return -1;
    }

    pid = fork();
    if (pid < 0) {
        return -1;
    }
    if (pid == 0) {
        execvp(argv[0], argv);
        _exit(127);
    }
    if (waitpid(pid, &status, 0) < 0) {
        return -1;
    }
    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    return -1;
}

int mqtt_run_conf2mqtt(const char *file)
{
    char *argv[3];

    if (!mqtt_safe_token(file)) {
        if (debug) {
            printf("Rejected unsafe conf2mqtt topic token\n");
        }
        return -1;
    }

    argv[0] = CONF2MQTT_SCRIPT;
    argv[1] = (char *) file;
    argv[2] = NULL;
    return mqtt_exec_argv(argv);
}

static int mqtt_replace_percent_s(char *dst, size_t dstsz, const char *src, const char *value)
{
    const char *pct;
    size_t pre, vlen, post;

    pct = strstr(src, "%s");
    if (pct == NULL) {
        if (strlen(src) >= dstsz) {
            return -1;
        }
        strcpy(dst, src);
        return 0;
    }
    pre = (size_t) (pct - src);
    vlen = strlen(value);
    post = strlen(pct + 2);
    if (pre + vlen + post >= dstsz) {
        return -1;
    }
    memcpy(dst, src, pre);
    memcpy(dst + pre, value, vlen);
    memcpy(dst + pre + vlen, pct + 2, post + 1);
    return 0;
}

int mqtt_run_ipc_template(const char *tmpl, const char *value)
{
    char expanded[MQTT_CMD_MAX_ARG];
    char argbuf[MQTT_CMD_MAX_ARGS][MQTT_CMD_MAX_ARG];
    char *argv[MQTT_CMD_MAX_ARGS + 1];
    char qs[MQTT_CMD_MAX_ARG];
    const char *p;
    int argc = 0;
    int rc;

    if (tmpl == NULL || tmpl[0] == '\0') {
        return -1;
    }
    if (value == NULL) {
        value = "";
    }
    if (!mqtt_safe_value(value)) {
        if (debug) {
            printf("Rejected unsafe MQTT payload for command execution\n");
        }
        return -1;
    }

    /* QUERY_STRING="..." /path  — set env and exec the script, no shell. */
    if (strncmp(tmpl, "QUERY_STRING=\"", 14) == 0) {
        const char *endq;
        const char *script;
        char inner[MQTT_CMD_MAX_ARG];
        size_t inner_len;

        endq = strchr(tmpl + 14, '"');
        if (endq == NULL) {
            return -1;
        }
        inner_len = (size_t) (endq - (tmpl + 14));
        if (inner_len >= sizeof(inner)) {
            return -1;
        }
        memcpy(inner, tmpl + 14, inner_len);
        inner[inner_len] = '\0';
        if (mqtt_replace_percent_s(qs, sizeof(qs), inner, value) != 0) {
            return -1;
        }
        script = endq + 1;
        while (*script == ' ') {
            script++;
        }
        if (script[0] != '/') {
            return -1;
        }
        if (setenv("QUERY_STRING", qs, 1) != 0) {
            return -1;
        }
        argv[0] = (char *) script;
        argv[1] = NULL;
        rc = mqtt_exec_argv(argv);
        unsetenv("QUERY_STRING");
        return rc;
    }

    if (mqtt_replace_percent_s(expanded, sizeof(expanded), tmpl, value) != 0) {
        return -1;
    }

    p = expanded;
    while (*p != '\0' && argc < MQTT_CMD_MAX_ARGS) {
        size_t n = 0;
        while (*p == ' ') {
            p++;
        }
        if (*p == '\0') {
            break;
        }
        while (*p != '\0' && *p != ' ') {
            if (n + 1 >= MQTT_CMD_MAX_ARG) {
                return -1;
            }
            argbuf[argc][n++] = *p++;
        }
        argbuf[argc][n] = '\0';
        argv[argc] = argbuf[argc];
        argc++;
    }
    if (argc == 0) {
        return -1;
    }
    argv[argc] = NULL;

    /* Prefer the yi-hack ipc_cmd binary when the template names it bare. */
    if (strcmp(argv[0], "ipc_cmd") == 0) {
        argv[0] = "/home/yi-hack/bin/ipc_cmd";
    }

    return mqtt_exec_argv(argv);
}
