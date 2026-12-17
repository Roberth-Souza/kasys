"""
Collects data about running processes
"""

import os
import pwd
import signal
import time
from dataclasses import dataclass
from datetime import datetime

from kasys.collectors import cpu

PROC_FOLDER = "/proc"
RSS_POSITION = 21
STARTTIME_POSITION = 19
PPID_POSITION = 1
REAL_UID_POSITION = 1
BTIME_POSITION = 1
NUM_THREADS_POSITION = 17
STATE_POSITION = 0
ZOMBIE_STATE = "Z"
PAGE_SIZE = os.sysconf("SC_PAGE_SIZE")
CLOCK_TICKS = os.sysconf("SC_CLK_TCK")
CPU_UTIME_POSITION = 11
CPU_STIME_POSITION = 12


@dataclass(frozen=True)
class Process:
    pid: int
    ppid: int
    uid: int
    user_name: str | None
    name: str
    exe: str | None
    cmdline: str | None
    mem_bytes: int
    cpu_percent: float
    num_threads: int
    zombie: bool  # exited, waiting for its parent; signals do nothing
    started_at: datetime


# TODO: shrink this class: move the get_processes loop body to its own method,
# turn the two staticmethods into module functions.
class ProcessSample:
    def __init__(self) -> None:
        self.previous_ticks: dict[tuple[int, datetime], int] = {}
        self.previous_tick_total: int = calc_total_tick()
        self.boot_time: int = parse_btime(cpu.read_stat_proc())
        _ = self.get_processes()

    def calc_total_tick_delta(self) -> int:
        current_tick_total: int = calc_total_tick()
        total_tick_delta = current_tick_total - self.previous_tick_total
        self.previous_tick_total = current_tick_total
        return total_tick_delta

    def get_started_at(self, split_stats: list[str]) -> datetime:
        starttime = parse_starttime(split_stats)
        return calc_process_starttime(self.boot_time, starttime)

    def is_same_process(self, pid: int, started_at: datetime) -> bool:
        try:
            split_stats = split_stat_fields(read_raw_pid(pid))
            return self.get_started_at(split_stats) == started_at
        except FileNotFoundError, ProcessLookupError:
            return False

    @staticmethod
    def calc_tick_delta(
        key: tuple[int, datetime], current_tick: int, previous_ticks: dict[tuple[int, datetime], int]
    ) -> int:
        if key not in previous_ticks:
            delta = 0
        else:
            delta = current_tick - previous_ticks[key]
        return delta

    @staticmethod
    def calc_process_tick_percentage(process_delta: int, total_tick_delta: int) -> float:
        if total_tick_delta == 0:
            return 0.0
        process_tick_percentage = process_delta / total_tick_delta * 100
        return process_tick_percentage

    def get_processes(self) -> list[Process]:
        pids_list = list_pids()
        parsed_pid_list = parse_pid_list(pids_list)
        total_tick_delta = self.calc_total_tick_delta()
        processes: list[Process] = []
        current_ticks: dict[tuple[int, datetime], int] = {}
        for pid in parsed_pid_list:
            try:
                stat = read_raw_pid(pid)
                split_stats = split_stat_fields(stat)
                ppid = parse_ppid(split_stats)
                uid = parse_uid(read_status(pid))
                started_at = self.get_started_at(split_stats)
                user_name = get_user_name(uid)
                name = parse_process_name(stat)
                exe = read_exe(pid)
                cmdline = parse_cmdline(read_cmdline(pid))
                pages = parse_rss(split_stats)
                rss_bytes = page_to_bytes(pages)
                num_threads = parse_num_threads(split_stats)
                zombie = parse_zombie(split_stats)
                cpu_tick = parse_cpu_ticks(split_stats)
                key = (pid, started_at)
                current_ticks[key] = cpu_tick
                process_delta = self.calc_tick_delta(key, cpu_tick, self.previous_ticks)
                process_tick_percentage = self.calc_process_tick_percentage(process_delta, total_tick_delta)
                process = Process(
                    pid=pid,
                    ppid=ppid,
                    uid=uid,
                    user_name=user_name,
                    name=name,
                    cmdline=cmdline,
                    exe=exe,
                    mem_bytes=rss_bytes,
                    cpu_percent=process_tick_percentage,
                    num_threads=num_threads,
                    zombie=zombie,
                    started_at=started_at,
                )
                processes.append(process)

            except FileNotFoundError, ProcessLookupError:
                continue

        self.previous_ticks = current_ticks
        return processes


def list_pids() -> list[str]:
    raw_pids = os.listdir(PROC_FOLDER)
    return raw_pids


def parse_pid_list(raw_pids: list[str]) -> list[int]:
    return [int(pid) for pid in raw_pids if pid.isdigit()]


def read_status(raw_pid: int) -> str:
    with open(f"{PROC_FOLDER}/{raw_pid}/status", "r") as raw_status:
        return raw_status.read()


def parse_uid(raw_status: str) -> int:
    for line in raw_status.splitlines():
        if line.startswith("Uid:"):
            return int(line.split()[REAL_UID_POSITION])
    raise ValueError("no Uid line in status")


def parse_btime(raw_stat_proc: str) -> int:
    split_stat_proc = raw_stat_proc.splitlines()
    for line in split_stat_proc:
        if line.startswith("btime"):
            return int(line.split()[BTIME_POSITION])
    raise ValueError("Could not find btime line in proc stat")


def get_user_name(uid: int) -> str | None:
    try:
        user_name = pwd.getpwuid(uid).pw_name
        return user_name
    except KeyError:
        # This happens when a uid has no user
        return None


def read_cmdline(raw_pid: int) -> str:
    with open(f"{PROC_FOLDER}/{raw_pid}/cmdline", "r", errors="replace") as raw_cmdline:
        return raw_cmdline.read()


def parse_cmdline(raw_cmdline: str) -> str | None:
    stripped_line = raw_cmdline.strip("\x00")
    if stripped_line:
        parsed_cmdline = stripped_line.replace("\x00", " ")
        return parsed_cmdline
    return None  # Process without cmdline


def read_raw_pid(raw_pid: int) -> str:
    with open(f"{PROC_FOLDER}/{raw_pid}/stat", "r") as raw_process:
        process = raw_process.read()
    return process


def split_stat_fields(stat: str) -> list[str]:
    start = stat.rfind(")")
    return stat[start + 1 :].split()


def read_exe(raw_pid: int) -> str | None:
    try:
        return os.readlink(f"{PROC_FOLDER}/{raw_pid}/exe")
    except PermissionError, FileNotFoundError:
        # PermissionError = When the process belongs to another user
        # or for some other reason the permission to read was denied ( kasys runs without root )

        # FileNotFoundError = the process has no executable to point to anymore:
        # a zombie (exited, waiting for its parent to read the exit code) or a
        # process that exited between reading stat and this readlink.
        # Both are normal, not errors: no warning, and the process stays in the list.
        # The front tells the cases apart by uid (own process -> not a permission issue).
        return None


def parse_process_name(stat: str) -> str:
    start = stat.find("(")
    finish = stat.rfind(")")
    return stat[start + 1 : finish]


def parse_rss(parsed_split_stats: list[str]) -> int:
    return int(parsed_split_stats[RSS_POSITION])


def parse_ppid(parsed_split_stats: list[str]) -> int:
    return int(parsed_split_stats[PPID_POSITION])


def parse_zombie(parsed_split_stats: list[str]) -> bool:
    return parsed_split_stats[STATE_POSITION] == ZOMBIE_STATE


def parse_num_threads(parsed_split_stats: list[str]) -> int:
    return int(parsed_split_stats[NUM_THREADS_POSITION])


def parse_starttime(parsed_split_stats: list[str]) -> int:
    return int(parsed_split_stats[STARTTIME_POSITION])


def calc_process_starttime(btime: int, starttime: int) -> datetime:
    converted_starttime = starttime / CLOCK_TICKS
    return datetime.fromtimestamp(btime + converted_starttime)


def send_sigterm(pid: int) -> None:
    # Asks the process to quit: it can save its work first, or ignore it.
    # Raises ProcessLookupError (pid gone) or PermissionError (not the user's);
    # the bridge turns each one into a message.
    os.kill(pid, signal.SIGTERM)


def send_sigkill(pid: int) -> None:
    # The kernel removes the process at once: it can't catch or ignore it,
    # and nothing unsaved survives. Same exceptions as send_sigterm.
    os.kill(pid, signal.SIGKILL)


def page_to_bytes(pages: int) -> int:
    return pages * PAGE_SIZE


def parse_cpu_ticks(split_stats: list[str]) -> int:
    return int(split_stats[CPU_STIME_POSITION]) + int(split_stats[CPU_UTIME_POSITION])


def calc_total_tick() -> int:
    raw_proc = cpu.read_stat_proc()
    parsed_proc = cpu.parse_stat(raw_proc)
    proc_sum = cpu.calc_proc_sum(parsed_proc).total
    return proc_sum


if __name__ == "__main__":
    sampler = ProcessSample()
    while True:
        print(sampler.get_processes())
        time.sleep(1)
