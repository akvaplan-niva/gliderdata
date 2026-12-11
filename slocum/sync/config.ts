import type { SyncCommand, SyncConfig } from "./types.ts";

export class ConfigError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "ConfigError";
  }
}

export const DEFAULT_STATE_DB_PATH = "/var/lib/slocum-sync/state.db";
export const DEFAULT_STAGING_ROOT = "/srv/r2/realtime/slocum";
export const DEFAULT_DOCKSERVER_ROOT =
  "/var/opt/sfmc-dockserver/stations/default/gliders";
export const DEFAULT_CACHE_DIR =
  "/var/opt/sfmc-dataserver/stations/default/dataFiles/cache";
export const DEFAULT_FALLBACK_CACHE_DIR =
  "/home/ubuntu/gliderdata/slocum/scripts/cache";
export const DEFAULT_RTD_URL = "https://rtd.akvaplan.no";
export const DEFAULT_BATCH_SIZE = 200;

const VALID_COMMANDS = new Set<SyncCommand>([
  "sync",
  "bootstrap",
  "backfill-xba",
  "flush-outbox",
  "retry-xba",
  "status",
]);

function parseBoolEnv(val: string | undefined): boolean {
  if (!val) return false;
  const norm = val.trim().toLowerCase();
  return norm === "1" || norm === "true" || norm === "yes" || norm === "on";
}

function parseBoolFlagValue(val: string): boolean {
  const norm = val.trim().toLowerCase();
  if (norm === "1" || norm === "true" || norm === "yes" || norm === "on") {
    return true;
  }
  if (norm === "0" || norm === "false" || norm === "no" || norm === "off") {
    return false;
  }
  throw new ConfigError(`Invalid boolean value: ${val}`);
}

function buildPgUrlFromEnv(
  env: Record<string, string | undefined>,
): string | undefined {
  const host = env.PGHOST?.trim();
  const database = env.PGDATABASE?.trim();
  if (!host && !database) {
    return undefined;
  }
  const user = env.PGUSER?.trim() || "postgres";
  const password = env.PGPASSWORD ?? "";
  const port = env.PGPORT?.trim() || "5432";
  const dbName = database || "postgres";
  const auth = password
    ? `${encodeURIComponent(user)}:${encodeURIComponent(password)}`
    : encodeURIComponent(user);
  return `postgres://${auth}@${host || "localhost"}:${port}/${encodeURIComponent(dbName)}`;
}

function parseIsoDateArg(name: string, value: string): string {
  const trimmed = value.trim();
  if (!trimmed) {
    throw new ConfigError(`${name} cannot be empty`);
  }
  const ms = Date.parse(trimmed);
  if (!Number.isFinite(ms)) {
    throw new ConfigError(`Invalid ${name} ISO-8601 timestamp: ${value}`);
  }
  return new Date(ms).toISOString();
}

export function normalizeRtdUrl(raw: string): string {
  let parsed: URL;
  try {
    parsed = new URL(raw);
  } catch {
    throw new ConfigError(`Invalid RTD URL: ${raw}`);
  }
  if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
    throw new ConfigError(
      `Invalid RTD URL protocol "${parsed.protocol}" (expected http: or https:)`,
    );
  }
  return raw.replace(/\/+$/, "");
}

export function redactUrlCredentials(rawUrl: string): string {
  try {
    const parsed = new URL(rawUrl);
    if (parsed.password) {
      parsed.password = "***";
    }
    if (parsed.username && !parsed.password) {
      parsed.username = "***";
    }
    return parsed.toString();
  } catch {
    return rawUrl.replace(/\/\/([^:@/]+):([^@/]+)@/g, "//$1:***@");
  }
}

export function redactConfig(
  config: SyncConfig,
): Omit<SyncConfig, "rtdPassword" | "pgUrl"> & {
  rtdPassword: string;
  pgUrl?: string;
} {
  return {
    ...config,
    rtdPassword: config.rtdPassword ? "***" : "",
    pgUrl: config.pgUrl ? redactUrlCredentials(config.pgUrl) : undefined,
  };
}

export function parseConfig(
  args: readonly string[] = Deno.args,
  env: Record<string, string | undefined> = Deno.env.toObject(),
): SyncConfig {
  let command: SyncCommand = "sync";
  let commandSet = false;

  let dryRun = parseBoolEnv(env.SLOCUM_DRY_RUN);
  let glider: string | undefined;
  let deployment: string | undefined;
  let since: string | undefined;
  let until: string | undefined;
  let stateDbPath = env.SLOCUM_STATE_DB?.trim() || DEFAULT_STATE_DB_PATH;
  let stagingRoot = env.SLOCUM_STAGING_ROOT?.trim() || DEFAULT_STAGING_ROOT;
  let dockserverRoot =
    env.SFMC_DOCKSERVER_GLIDERS_DIR?.trim() || DEFAULT_DOCKSERVER_ROOT;
  let cacheDir = env.SLOCUM_CAC_CACHE?.trim() || DEFAULT_CACHE_DIR;
  let fallbackCacheDir =
    env.SLOCUM_CAC_FALLBACK_CACHE?.trim() || DEFAULT_FALLBACK_CACHE_DIR;
  let rtdUrl = env.AKVAPLAN_RTD?.trim() || DEFAULT_RTD_URL;
  let rtdUser = env.RTD_API_USER?.trim() || "";
  let rtdPassword = env.RTD_API_KEY_CREATE ?? "";
  let pgUrl = env.DATABASE_URL?.trim() || buildPgUrlFromEnv(env);
  let tsvDir = env.SLOCUM_TSV_DIR?.trim() || undefined;
  let skipPostgres = false;
  let batchSize = DEFAULT_BATCH_SIZE;
  let force = false;
  let json = false;
  let updateCursors = false;
  let help = false;

  for (let i = 0; i < args.length; i++) {
    const arg = args[i];

    if (arg === "-h" || arg === "--help") {
      help = true;
      continue;
    }

    if (!arg.startsWith("-")) {
      if (!commandSet && VALID_COMMANDS.has(arg as SyncCommand)) {
        command = arg as SyncCommand;
        commandSet = true;
        continue;
      }
      throw new ConfigError(`Unexpected positional argument or unknown command: ${arg}`);
    }

    const eqIdx = arg.indexOf("=");
    const flag = eqIdx === -1 ? arg : arg.slice(0, eqIdx);
    const inlineVal = eqIdx === -1 ? undefined : arg.slice(eqIdx + 1);

    const nextValue = (): string => {
      if (inlineVal !== undefined) {
        return inlineVal;
      }
      if (i + 1 >= args.length) {
        throw new ConfigError(`Missing value for flag ${flag}`);
      }
      i += 1;
      return args[i];
    };

    switch (flag) {
      case "--dry-run":
        dryRun = inlineVal !== undefined ? parseBoolFlagValue(inlineVal) : true;
        break;
      case "--glider":
        glider = nextValue().trim() || undefined;
        break;
      case "--deployment":
        deployment = nextValue().trim() || undefined;
        break;
      case "--since":
        since = parseIsoDateArg("--since", nextValue());
        break;
      case "--until":
        until = parseIsoDateArg("--until", nextValue());
        break;
      case "--state-db":
        stateDbPath = nextValue().trim();
        if (!stateDbPath) throw new ConfigError("--state-db cannot be empty");
        break;
      case "--staging-root":
        stagingRoot = nextValue().trim();
        if (!stagingRoot) throw new ConfigError("--staging-root cannot be empty");
        break;
      case "--dockserver-root":
        dockserverRoot = nextValue().trim();
        if (!dockserverRoot) {
          throw new ConfigError("--dockserver-root cannot be empty");
        }
        break;
      case "--cache-dir":
        cacheDir = nextValue().trim();
        if (!cacheDir) throw new ConfigError("--cache-dir cannot be empty");
        break;
      case "--fallback-cache-dir":
        fallbackCacheDir = nextValue().trim();
        if (!fallbackCacheDir) {
          throw new ConfigError("--fallback-cache-dir cannot be empty");
        }
        break;
      case "--rtd-url":
        rtdUrl = nextValue().trim();
        break;
      case "--rtd-user":
        rtdUser = nextValue().trim();
        break;
      case "--rtd-password":
        rtdPassword = nextValue();
        break;
      case "--pg-url":
        pgUrl = nextValue().trim() || undefined;
        break;
      case "--tsv-dir":
        tsvDir = nextValue().trim() || undefined;
        break;
      case "--skip-postgres":
        skipPostgres = inlineVal !== undefined
          ? parseBoolFlagValue(inlineVal)
          : true;
        break;
      case "--batch-size": {
        const rawBatch = nextValue();
        const parsed = Number(rawBatch);
        if (!Number.isInteger(parsed) || parsed < 1) {
          throw new ConfigError(
            `--batch-size must be a positive integer, got: ${rawBatch}`,
          );
        }
        batchSize = parsed;
        break;
      }
      case "--force":
        force = inlineVal !== undefined ? parseBoolFlagValue(inlineVal) : true;
        break;
      case "--json":
        json = inlineVal !== undefined ? parseBoolFlagValue(inlineVal) : true;
        break;
      case "--update-cursors":
        updateCursors = inlineVal !== undefined
          ? parseBoolFlagValue(inlineVal)
          : true;
        break;
      default:
        throw new ConfigError(`Unknown CLI flag: ${flag}`);
    }
  }

  rtdUrl = normalizeRtdUrl(rtdUrl);
  const parsedRtd = new URL(rtdUrl);

  if (
    !help &&
    !dryRun &&
    command !== "status" &&
    parsedRtd.hostname.toLowerCase() === "rtd.akvaplan.no" &&
    (!rtdUser || !rtdPassword)
  ) {
    throw new ConfigError(
      "Live RTD target rtd.akvaplan.no requires non-empty RTD_API_USER (--rtd-user) and RTD_API_KEY_CREATE (--rtd-password) unless --dry-run is set",
    );
  }

  if (since && until && Date.parse(since) > Date.parse(until)) {
    throw new ConfigError(
      `--since (${since}) must not be after --until (${until})`,
    );
  }

  return {
    command,
    dryRun,
    glider,
    deployment,
    since,
    until,
    stateDbPath,
    stagingRoot,
    dockserverRoot,
    cacheDir,
    fallbackCacheDir,
    rtdUrl,
    rtdUser,
    rtdPassword,
    pgUrl,
    tsvDir,
    skipPostgres,
    batchSize,
    force,
    json,
    updateCursors,
    help,
  };
}

export function formatCliHelp(): string {
  return `Usage: deno run -A slocum/sync/cli.ts <subcommand> [flags]

Subcommands:
  sync          Run one incremental sync cycle across all 4 streams (default)
  bootstrap     Replay historical events to staging and RTD /stream/slocum
  backfill-xba  Scan from-glider/ for binary files, convert to XBA, and stage/POST
  flush-outbox  Deliver ready pending items in SQLite outbox
  retry-xba     Retry pending entries in xba_retry
  status        Print SQLite state summary as JSON

Flags:
  --dry-run                Stage/convert locally without HTTP POSTs or state.db writes
  --glider <name>          Restrict filesystem/xba_retry work (or bootstrap/backfill) to glider
  --deployment <name>      Filter by glider_deployments.name
  --since <iso>            Lower bound UTC ISO-8601 timestamp
  --until <iso>            Upper bound UTC ISO-8601 timestamp
  --state-db <path>        SQLite state.db path (env: SLOCUM_STATE_DB)
  --staging-root <dir>     R2 staging root (env: SLOCUM_STAGING_ROOT)
  --dockserver-root <dir>  Dockserver gliders dir (env: SFMC_DOCKSERVER_GLIDERS_DIR)
  --cache-dir <dir>        Primary .cac directory (env: SLOCUM_CAC_CACHE)
  --fallback-cache-dir <dir> Secondary .cac directory (env: SLOCUM_CAC_FALLBACK_CACHE)
  --rtd-url <url>          RTD base URL (env: AKVAPLAN_RTD)
  --rtd-user <user>        RTD Basic Auth user (env: RTD_API_USER)
  --rtd-password <secret>  RTD Basic Auth password (env: RTD_API_KEY_CREATE)
  --pg-url <url>           Postgres URL (env: DATABASE_URL)
  --tsv-dir <dir>          TSV fixture directory instead of Postgres (env: SLOCUM_TSV_DIR)
  --skip-postgres          Skip Postgres and run filesystem/log/outbox/retry steps
  --batch-size <n>         Max NDJSON events per /stream/slocum outbox batch (default: 200)
  --force                  Reprocess matching files or flush outbox ignoring backoff
  --json                   Emit structured JSON summary to stdout
  --update-cursors         Advance sync cursors during bootstrap
  -h, --help               Show this help message
`;
}
