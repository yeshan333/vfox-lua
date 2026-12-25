#!/usr/bin/env bash
set -euo pipefail

# A fresh project has no selection from vfox use -p. Both unqualified path
# commands must resolve its .lua-version to the SDK this job just built.
prefix="$(vfox info "lua@$LUA_VERSION")/lua-$LUA_VERSION"
project=$(mktemp -d "$RUNNER_TEMP/lua-project.XXXXXX")
cd "$project"
printf 'lua-%s\n' "$LUA_VERSION" > .lua-version
include=$(vfox include-path lua)
lib=$(vfox lib-path lua)
test "$include" -ef "$prefix/include"
test "$lib" -ef "$prefix/lib"

cc -I"$include" -x c - -x none "$lib/liblua.a" -lm -ldl -o check-lua <<'C'
#include <stdio.h>
#include <lua.h>
#include <lauxlib.h>

int main(void) {
    lua_State *L = luaL_newstate();
    if (!L) return 1;
    luaL_checkversion(L);
    puts(LUA_RELEASE);
    lua_close(L);
    return 0;
}
C
./check-lua | grep -Fx "Lua $LUA_VERSION"
