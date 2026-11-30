#!/usr/bin/env bash
# pg.sh | دوال مشتركة لتجهيز PostgreSQL (بتتحمّل من run_pipeline.sh).
# لو عندك PostgreSQL شغّال بالفعل على PGHOST/PGPORT بيستخدمه، ولو لأ بيثبّت ويشغّل واحد محلي مؤقت.

export PGHOST="${PGHOST:-localhost}" PGPORT="${PGPORT:-5432}" PGUSER="${PGUSER:-postgres}"
export PGDATABASE="${PGDATABASE:-amira}"
PGDATA_DIR="${PGDATA_DIR:-/tmp/amira_pg_data}"
PG_LOG="${PG_LOG:-/tmp/amira_pg.log}"

install_deps() {                         # PostgreSQL + psycopg2 لو مش موجودين
    if ! command -v psql >/dev/null 2>&1; then
        echo "تثبيت PostgreSQL..."
        apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq postgresql postgresql-client >/dev/null
    fi
    if ! python3 -c "import psycopg2" 2>/dev/null; then
        pip install psycopg2-binary --break-system-packages -q 2>/dev/null || pip install psycopg2-binary -q
    fi
}

pg_bin() { ls -d /usr/lib/postgresql/*/bin 2>/dev/null | sort -V | tail -1; }

start_server() {                         # يشغّل سيرفر محلي لو مفيش سيرفر على البورت
    if pg_isready -q -h "$PGHOST" -p "$PGPORT"; then echo "PostgreSQL شغّال بالفعل"; return; fi
    local BIN; BIN="$(pg_bin)"
    [ -n "$BIN" ] || { echo "مش لاقي PostgreSQL" >&2; exit 1; }
    if [ ! -f "$PGDATA_DIR/PG_VERSION" ]; then
        mkdir -p "$PGDATA_DIR"
        if [ "$(id -u)" = "0" ]; then
            chown postgres:postgres "$PGDATA_DIR"
            su postgres -c "$BIN/initdb -D $PGDATA_DIR -A trust -E UTF8 >/dev/null"
        else
            "$BIN/initdb" -D "$PGDATA_DIR" -A trust -E UTF8 >/dev/null
        fi
    fi
    rm -f "$PGDATA_DIR/postmaster.pid"
    local OPTS="-c listen_addresses=localhost -c port=$PGPORT -c unix_socket_directories=/tmp"
    if [ "$(id -u)" = "0" ]; then
        su postgres -c "$BIN/pg_ctl -D $PGDATA_DIR -l $PG_LOG -o '$OPTS' start -w" >/dev/null
    else
        "$BIN/pg_ctl" -D "$PGDATA_DIR" -l "$PG_LOG" -o "$OPTS" start -w >/dev/null
    fi
    pg_isready -h "$PGHOST" -p "$PGPORT"
}

recreate_db() {                          # قاعدة فاضية جديدة في كل تشغيل (الـ pipeline قابل للإعادة)
    PGDATABASE=postgres dropdb --if-exists "$PGDATABASE"
    PGDATABASE=postgres createdb "$PGDATABASE"
}
