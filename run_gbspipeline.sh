#!/bin/bash

print_help() {
echo "
run_gbspipeline.sh runs a genotyping-by-sequencing processing pipeline. The pipeline will read FASTQ files out of INPUT_DIR and write results into OUTPUT_DIR. 

Usage:
${0} INPUT_DIR OUTPUT_DIR

example:

${0} /home/remucald/shared/disaster_recovery/copy_original_files /home/remucald/shared/gbs_output
"
}

check_arguments() {



    # check primary arguments
    if [ "$1" == "" ]; then
        echo "requires two arguments. See help with ./run_gbspipeline.sh --help"
        exit 1
    fi

    if [ "$1" == "--help" ]; then
        print_help
        exit 1
    fi
    
    if [ ! -d "$1" ]; then
        echo "Error: first argument must be a directory.  See help with ./run_gbspipeline.sh --help"
        exit 1
    fi
    
    if [ "$2" == "" ]; then
        echo "Error: must give OUTPUT_DIR as second argument.  See help with ./run_gbspipeline.sh --help"
        exit 1
    fi
    
    if [ ! -d "$2" ]; then
        echo "$2 is not a directory, attempting to make it."
        mkdir $2
    fi
}

# check arguments should only pass if an input directory, and an output directory (or path to a writable loc) is given
check_arguments $@

scripts_dir=$(dirname "$(realpath "$0")")
INPUT_DIR=$1
OUTPUT_DIR=$2

# get user information
user_id=$USER
user_email=${user_id}@umn.edu

# now check if there are fastq files in the INPUT_DIR
cd $INPUT_DIR

fq_files=($(find . -maxdepth 1 -type f \( -name "*.fastq.gz" -o -name "*.fq.gz" \) -printf "%f\n"))
n_files="${#fq_files[@]}"
array_range=$(( ${#fq_files[@]} - 1 )) # because zero-ordered

if [ "$n_files" == "0" ]; then
    echo "no .fastq.gz or .fq.gz files found. Are you sure INPUT_DIR is correct? Exiting."
    exit 1
fi

echo "$n_files fastq files found. Starting pipeline.
"

echo $scripts_dir

mkdir -p ${OUTPUT_DIR}/slurm_logs

### check if gbstrim is already done
run_gbstrim=TRUE
gbstrim_done_files=($(find ${OUTPUT_DIR}/trimmed_fastqs -maxdepth 1 -type f -name "*.DONE" -printf "%f\n"))
n_gbstrim_done_files="${#gbstrim_done_files[@]}"
if [ "$n_gbstrim_done_files" == "$n_files" ]; then
    echo "$n_files .DONE files found in ${OUTPUT_DIR}/trimmed_fastq, skipping trimming..."
    run_gbstrim=FALSE
fi

### run gbstrim
if [ "$run_gbstrim" == "TRUE" ]; then
    echo "submitting trimming job..."
    
    trim_job_output=$(sbatch -o "${OUTPUT_DIR}/slurm_logs/gbstrim_%j.out" \
            -e "${OUTPUT_DIR}/slurm_logs/gbstrim_%j.err" \
            --mail-user "$user_email" \
            --array=0-${array_range} \
            ${scripts_dir}/gbstrim.sbatch ${INPUT_DIR} ${OUTPUT_DIR})
    
    # Extract the job ID from the output of the first sbatch command
    trim_job_id=$(echo "$trim_job_output" | awk '{print $4}')
    echo "gbs trimming job submitted as $trim_job_id"
fi

# submit bwa_mapping.sbatch with a dependency only if gbstrim.sbatch was run
if [ "$run_gbstrim" == "TRUE" ]; then

    mapping_job_id=$(sbatch -o "${OUTPUT_DIR}/slurm_logs/bwa_mapping_%j.out" \
                -e "${OUTPUT_DIR}/slurm_logs/bwa_mapping_%j.err" \
                --mail-user "$user_email" \
                --array=0-${array_range} \
                --dependency=afterok:$trim_job_id \
                ${scripts_dir}/bwa_mapping.sbatch ${OUTPUT_DIR})
    mapping_job_id=$(echo "$mapping_job_id" | awk '{print $4}')
    echo "mapping job submitted as $mapping_job_id, with dependency on gbstrim job"
else
    mapping_job_id=$(sbatch -o "${OUTPUT_DIR}/slurm_logs/bwa_mapping_%j.out" \
                -e "${OUTPUT_DIR}/slurm_logs/bwa_mapping_%j.err" \
                --mail-user "$user_email" \
                --array=0-${array_range} \
                ${scripts_dir}/bwa_mapping.sbatch ${OUTPUT_DIR})
    mapping_job_id=$(echo "$mapping_job_id" | awk '{print $4}')
    echo "mapping job submitted as $mapping_job_id"
fi