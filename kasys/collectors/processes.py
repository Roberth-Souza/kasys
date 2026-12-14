"""
Collects data about running processes
"""

import os
import pwd
import time
from dataclasses import dataclass

from kasys.collectors import cpu

PROC_FOLDER = "/proc"
RSS_POSITION = 21
PPID_POSITION = 1
REAL_UID_POSITION = 1
NUM_THREADS_POSITION = 17
PAGE_SIZE = os.sysconf("SC_PAGE_SIZE")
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


class ProcessSample:
    def __init__(self) -> None:
        self.previous_ticks: dict[int, int] = {}
        self.previous_tick_total: int = calc_total_tick()
        _ = self.get_processes()

    def calc_total_tick_delta(self) -> int:
        current_tick_total: int = calc_total_tick()
        total_tick_delta = current_tick_total - self.previous_tick_total
        self.previous_tick_total = current_tick_total
        return total_tick_delta

    @staticmethod
    def calc_tick_delta(pid: int, current_tick: int, previous_ticks: dict[int, int]) -> int:
        if pid not in previous_ticks:
            delta = 0
        else:
            delta = current_tick - previous_ticks[pid]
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
        current_ticks: dict[int, int] = {}
        for pid in parsed_pid_list:
            try:
                stat = read_raw_pid(pid)
                split_stats = split_stat_fields(stat)
                ppid = parse_ppid(split_stats)
                uid = parse_uid(read_status(pid))
                user_name = get_user_name(uid)
                name = parse_process_name(stat)
                exe = read_exe(pid)
                cmdline = parse_cmdline(read_cmdline(pid))
                pages = parse_rss(split_stats)
                rss_bytes = page_to_bytes(pages)
                num_threads = parse_num_threads(split_stats)
                cpu_tick = parse_cpu_ticks(split_stats)
                current_ticks[pid] = cpu_tick
                process_delta = self.calc_tick_delta(pid, cpu_tick, self.previous_ticks)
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


def parse_num_threads(parsed_split_stats: list[str]) -> int:
    return int(parsed_split_stats[NUM_THREADS_POSITION])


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
