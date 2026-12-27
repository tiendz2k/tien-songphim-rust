#pragma once
// op + JSON vao, JSON ra ({"ok":...} hoac {"error":...}); free bang songphim_free.
char *songphim_call(const char *op, const char *json);
void songphim_free(char *p);
