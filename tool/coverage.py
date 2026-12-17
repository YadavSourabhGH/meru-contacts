"""Summarize executed lines in handwritten data/domain files from Flutter LCOV."""

from pathlib import Path


def report(path: Path) -> str:
    groups = {"Data": [0, 0], "Domain": [0, 0]}
    for record in path.read_text().split("end_of_record"):
        lines = record.strip().splitlines()
        source = next((line[3:] for line in lines if line.startswith("SF:")), "")
        if source.endswith(".g.dart"):
            continue
        group = "Data" if "/data/" in source else "Domain" if "/domain/" in source else None
        if group is None:
            continue
        for line in lines:
            if line.startswith("DA:"):
                count = int(line.split(",")[1])
                groups[group][0] += int(count > 0)
                groups[group][1] += 1
    total = [sum(values[i] for values in groups.values()) for i in range(2)]
    rows = ["| Layer | Covered / executable lines | Coverage |", "| --- | --- | --- |"]
    for group, (covered, executable) in [*groups.items(), ("Combined", total)]:
        percent = 100 * covered / executable if executable else 0
        rows.append(f"| {group} | {covered} / {executable} | {percent:.1f}% |")
    return "\n".join(rows)


if __name__ == "__main__":
    print(report(Path("coverage/lcov.info")))
