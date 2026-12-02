"""Encode the authored scene art and local score with FFmpeg (no browser required)."""
import argparse
from pathlib import Path
import subprocess

from compose import TIMING


def encode(name, stage, output):
    cuts = TIMING[name]
    fps = 24
    overlap = .42
    cmd = ["ffmpeg", "-hide_banner", "-loglevel","warning","-y","-filter_complex_threads","2"]
    filters = []
    for i, start in enumerate(cuts[:-1]):
        source_length = cuts[i+1] - start + (0 if i==0 else overlap/2) + overlap/2
        cmd.extend(["-framerate",str(fps),"-loop","1","-t",str(source_length),"-i",str(stage/f"s{i}.png")])
        filters.append(f"[{i}:v]format=yuv420p,setsar=1,settb=1/{fps}[s{i}]")
    cmd.extend(["-i",str(stage/"sound.wav")])
    previous="s0"
    for i, start in enumerate(cuts[1:-1],1):
        label=f"v{i}"
        filters.append(f"[{previous}][s{i}]xfade=transition=fade:duration={overlap}:offset={start-overlap/2}[{label}]")
        previous=label
    cmd.extend(["-filter_complex",";".join(filters),"-map",f"[{previous}]","-map",f"{len(cuts)-1}:a",
                "-t",str(cuts[-1]),"-r",str(fps),"-pix_fmt","yuv420p","-c:v","libx264","-crf","17",
                "-preset","medium","-c:a","aac","-b:a","128k","-movflags","+faststart",str(output)])
    subprocess.run(cmd,check=True)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("name",choices=TIMING)
    parser.add_argument("stage",type=Path)
    parser.add_argument("output",type=Path)
    args=parser.parse_args()
    encode(args.name,args.stage,args.output)
