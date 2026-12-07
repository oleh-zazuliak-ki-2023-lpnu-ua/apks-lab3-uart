#!/usr/bin/env python3
"""Побудова часових діаграм з VCD-файлу симуляції (build/tb_uart.vcd) -> docs/*.png.
Запуск із кореня репозиторію: python3 scripts/plot_waves.py
"""
import os, sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

VCD = sys.argv[1] if len(sys.argv) > 1 else "build/tb_uart.vcd"
OUT = "docs"
os.makedirs(OUT, exist_ok=True)


def parse_vcd(path):
    ids, scope, data = {}, [], {}
    t = 0
    with open(path) as f:
        for line in f:
            if line.startswith("$scope"):
                scope.append(line.split()[2])
            elif line.startswith("$upscope"):
                scope.pop()
            elif line.startswith("$var"):
                p = line.split()
                name = ".".join(scope + [p[4].split("[")[0]])
                ids.setdefault(p[3], []).append(name)
            elif line.startswith("$enddefinitions"):
                break
        for line in f:
            c = line[0]
            if c == "#":
                t = int(line[1:]) / 1e6           # fs -> ns
            elif c in "01xzUXZ":
                for n in ids.get(line[1:].strip(), []):
                    data.setdefault(n, []).append((t, line[0]))
            elif c == "b":
                v, i = line[1:].split()
                for n in ids.get(i, []):
                    data.setdefault(n, []).append((t, v))
    return data


D = parse_vcd(VCD)


def seg(name, t0, t1):
    ch = D[name]
    prev = ch[0][1]
    out = []
    for t, v in ch:
        if t <= t0:
            prev = v
            continue
        if t >= t1:
            break
        out.append((t, v))
    return [(t0, prev)] + out


def to_int(v):
    try:
        return int(v, 2)
    except ValueError:
        return None


def plot(fname, title, t0, t1, sigs, unit="us", marks=None, figw=12):
    k = {"us": 1e-3, "ns": 1.0}[unit]
    fig, axes = plt.subplots(len(sigs), 1, figsize=(figw, 0.62 * len(sigs) + 1.0), sharex=True)
    for ax, (label, name, kind) in zip(axes, sigs):
        s = seg(name, t0, t1)
        xs = [t * k for t, _ in s] + [t1 * k]
        if kind == "bit":
            ys = [1 if v == "1" else 0 for _, v in s]
            ax.step(xs, ys + [ys[-1]], where="post", color="#1f4e9c", lw=1.2)
            ax.set_ylim(-0.3, 1.4)
            ax.set_yticks([])
        else:  # шина / ціле число
            for i, (t, v) in enumerate(s):
                xa, xb = xs[i], xs[i + 1]
                n = to_int(v)
                ax.fill_between([xa, xb], 0.1, 0.9, color="#e8eef8", ec="#1f4e9c", lw=0.8)
                if (xb - xa) > (t1 - t0) * k * 0.025:
                    txt = (f"{n:02X}" if kind == "hex" else str(n)) if n is not None else v
                    ax.text((xa + xb) / 2, 0.5, txt, ha="center", va="center", fontsize=7.5)
            ax.set_ylim(0, 1)
            ax.set_yticks([])
        ax.set_ylabel(label, rotation=0, ha="right", va="center", fontsize=9)
        ax.grid(axis="x", color="#ddd", lw=0.5)
        for sp in ("top", "right", "left"):
            ax.spines[sp].set_visible(False)
    if marks:
        for x, txt in marks:
            axes[0].text(x * k, 1.3, txt, ha="center", va="bottom", fontsize=7.5, color="#b03030")
            for ax in axes:
                ax.axvline(x * k, color="#b03030", lw=0.5, ls=":")
    axes[-1].set_xlabel(f"Час, {'мкс' if unit == 'us' else 'нс'}")
    axes[-1].set_xlim(t0 * k, t1 * k)
    fig.suptitle(title, fontsize=11)
    fig.tight_layout()
    fig.savefig(os.path.join(OUT, fname), dpi=150)
    plt.close(fig)
    print("saved", fname)


def first_edge(name, val, after):
    for t, v in D[name]:
        if t > after and v == val:
            return t
    raise RuntimeError(name)


T_BIT = 8680.0
# 1) огляд усієї симуляції
plot("wave_overview.png", "Загальний вигляд симуляції (усі тести)", 0, 2_575_000, [
    ("txd", "tb_uart.txd", "bit"), ("tx_busy", "tb_uart.tx_busy", "bit"),
    ("rxd", "tb_uart.rxd", "bit"), ("loop_en", "tb_uart.loop_en", "bit"),
    ("rx_valid", "tb_uart.rx_valid", "bit"), ("rx_frame_err", "tb_uart.rx_frame_err", "bit")])

# 2) передача одного байта 0x55 з розміткою бітів
ts = first_edge("tb_uart.tx_start", "1", 0)
t_st = first_edge("tb_uart.txd", "0", ts)
labels = ["START"] + [f"D{i}" for i in range(8)] + ["STOP"]
marks = [(t_st + (i + 0.5) * T_BIT, l) for i, l in enumerate(labels)]
plot("wave_tx_byte.png", "Передавач: кадр байта 0x55 (8N1, 115200 біт/с)", ts - 2000, t_st + 10.6 * T_BIT, [
    ("tx_start", "tb_uart.tx_start", "bit"), ("tx_data", "tb_uart.tx_data", "hex"),
    ("bit_tick", "tb_uart.dut.tx_tick", "bit"), ("txd", "tb_uart.txd", "bit"),
    ("bit_idx", "tb_uart.dut.u_tx.bit_idx", "int"), ("shreg", "tb_uart.dut.u_tx.shreg", "hex"),
    ("tx_busy", "tb_uart.tx_busy", "bit"), ("tx_done", "tb_uart.tx_done", "bit")], marks=marks)

# 3) масштаб тактового сигналу біля запуску передачі
plot("wave_clk_zoom.png", "Запуск передачі: тактова частота 100 МГц (T = 10 нс)", ts - 40, ts + 120, [
    ("clk", "tb_uart.clk", "bit"), ("rst", "tb_uart.rst", "bit"),
    ("tx_start", "tb_uart.tx_start", "bit"), ("tx_data", "tb_uart.tx_data", "hex"),
    ("tx_busy", "tb_uart.tx_busy", "bit"), ("txd", "tb_uart.txd", "bit")], unit="ns")

# 4) прийом байта 0x3C (номінальна швидкість)
t_rx = first_edge("tb_uart.rxd", "0", 678_000)
marks = [(t_rx + (i + 0.5) * T_BIT, l) for i, l in enumerate(labels)]
plot("wave_rx_byte.png", "Приймач: прийом байта 0x3C (16-кратна передискретизація)", t_rx - 3000, t_rx + 10.5 * T_BIT, [
    ("rxd", "tb_uart.rxd", "bit"), ("rx_s2 (sync)", "tb_uart.dut.u_rx.rx_s2", "bit"),
    ("bit_idx", "tb_uart.dut.u_rx.bit_idx", "int"),
    ("shreg", "tb_uart.dut.u_rx.shreg", "hex"), ("rx_valid", "tb_uart.rx_valid", "bit"),
    ("rx_data", "tb_uart.rx_data", "hex")], marks=marks)

# 4b) перевірка старт-біта в середині (os_cnt = 7) та вибірка D0 (os_cnt = 15)
plot("wave_rx_start.png", "Приймач: виявлення фронту, перевірка середини старт-біта і вибірка D0",
     t_rx - 600, t_rx + 1.75 * T_BIT, [
    ("rxd", "tb_uart.rxd", "bit"), ("rx_s2 (sync)", "tb_uart.dut.u_rx.rx_s2", "bit"),
    ("os_tick", "tb_uart.dut.os_tick", "bit"), ("os_cnt", "tb_uart.dut.u_rx.os_cnt", "int"),
    ("bit_idx", "tb_uart.dut.u_rx.bit_idx", "int"), ("shreg", "tb_uart.dut.u_rx.shreg", "hex")],
     marks=[(t_rx + 0.5 * T_BIT, "середина START"), (t_rx + 1.5 * T_BIT, "вибірка D0")])

# 5) помилка кадру та завада
t_fe = first_edge("tb_uart.rxd", "0", 2_110_000)
plot("wave_rx_errors.png", "Приймач: помилка кадру (стоп-біт = 0) та ігнорування завади 1 мкс",
     t_fe - 5000, 2_330_000, [
    ("rxd", "tb_uart.rxd", "bit"), ("bit_idx", "tb_uart.dut.u_rx.bit_idx", "int"),
    ("rx_valid", "tb_uart.rx_valid", "bit"), ("rx_frame_err", "tb_uart.rx_frame_err", "bit")],
     marks=[(t_fe + 4.5 * T_BIT, "кадр 0xA5, стоп = 0"), (2_224_000 + 500, "завада 1 мкс")])

# 6) внутрішня петля
plot("wave_loopback.png", "Внутрішня петля TxD -> RxD: передача і прийом \"ZO\"", 2_330_000, 2_560_000, [
    ("loop_en", "tb_uart.loop_en", "bit"), ("tx_data", "tb_uart.tx_data", "hex"),
    ("txd", "tb_uart.txd", "bit"), ("tx_busy", "tb_uart.tx_busy", "bit"),
    ("rx_valid", "tb_uart.rx_valid", "bit"), ("rx_data", "tb_uart.rx_data", "hex")])
