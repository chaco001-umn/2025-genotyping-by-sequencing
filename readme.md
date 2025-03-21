# Genotyping By Sequencing pipeline 

Developed by Alissa Williams and Jeremy Chacón

Takes a set of fastqs, and output dir, and a population map text file, and does a complete analysis including trimming, mapping, [WIP]

## USAGE:

```
./run_gbspipeline.sh --help

./run_gbspipeline.sh [path/to/fastqs] [/path/to/output/dir] [/path/to/popmax.txt]
```
e.g.

```
./run_gbspipeline.sh /home/remucald/shared/disaster_recovery/Project_01 /scratch.global/remucald/Project01_results populations.txt
```

### TODO:
- Complete pipeline
- Refactor nested ifs into functions
- Add optional arguments (e.g. headcrop)
- Remove dependency on hard-linked files, like to gbstrim.pl