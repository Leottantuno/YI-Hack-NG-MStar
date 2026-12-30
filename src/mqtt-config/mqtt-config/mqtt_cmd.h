#ifndef MQTT_CMD_H
#define MQTT_CMD_H

/* Token from an MQTT topic segment: letters, digits, underscore only. */
int mqtt_safe_token(const char *s);

/* Payload used as an exec argument: reject shell metacharacters. */
int mqtt_safe_value(const char *s);

/* Run conf2mqtt.sh with an allowlisted config name. No shell. */
int mqtt_run_conf2mqtt(const char *file);

/* Run a validate.c ipc template with %s replaced by value. No shell. */
int mqtt_run_ipc_template(const char *tmpl, const char *value);

#endif
