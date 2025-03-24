#!/bin/bash

print_help() {
echo "
run_gbspipeline.sh runs a genotyping-by-sequencing processing pipeline. The pipeline will read FASTQ files out of INPUT_DIR and write results into OUTPUT_DIR. It also requires a text file as the third argument, which maps the fastq files to the population.  

Usage:
${0} INPUT_DIR OUTPUT_DIR POPULATION_MAP

example:

${0} /home/remucald/shared/disaster_recovery/copy_original_files /home/remucald/shared/gbs_output /home/remulcald/shared/pop_map.txt

An example pop_map.txt could look like this:
> head -100 pop_map.txt
101_S1_R1_001	WI_AbelmansGorge
108_S2_R1_001	WI_HemlockDraw
115_S3_R1_001	WI_PineHollow
210_S4_R1_001	MN_GrandRapids
218_S5_R1_001	MN_Cloquet
236_S6_R1_001	MN_Cloquet
257_S7_R1_001	MN_unknown
263_S8_R1_001	MN_UMLA_MilleLacs
301_S9_R1_001	SC_LakeJocassee
307_S10_R1_001	NC_HemlockBluffs

Basically, it must be a .txt file with two columns separated by a tab. The first column is the sample file prefix, and the second column is the biological population name.
"
}

check_arguments() {



    # check primary arguments
    if [ "$1" == "" ]; then
        echo "requires two arguments. See help with ./run_gbspipeline.sh --help. exiting. "
        exit 1
    fi

    if [ "$1" == "--help" ]; then
        print_help
        exit 1
    fi
    
    if [ ! -d "$1" ]; then
        echo "Error: first argument must be a directory.  See help with ./run_gbspipeline.sh --help. exiting."
        exit 1
    fi
    
    if [ "$2" == "" ]; then
        echo "Error: must give OUTPUT_DIR as second argument.  See help with ./run_gbspipeline.sh --help. exiting. "
        exit 1
    fi
    
    if [ ! -d "$2" ]; then
        echo "$2 is not a directory, attempting to make it."
        mkdir $2
    fi
    
    if [ ! -f "$3" ]; then
        echo "The third argument must be a full path to a text file specifying a population map. exiting."
        exit 1
    fi
}

# check arguments should only pass if an input directory, and an output directory (or path to a writable loc) is given
check_arguments $@

scripts_dir=$(dirname "$(realpath "$0")")
INPUT_DIR=$1
OUTPUT_DIR=$2
POP_MAP=$(realpath $3)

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

echo "$n_files fastq files found in $INPUT_DIR.
Checking $POP_MAP for fastq file prefixes..."

######
# Check if all prefixes in $POP_MAP exist in $INPUT_DIR as fastq files
######
mapfile -t pop_map_prefixes < <(cut -f1 $POP_MAP)
missing=()
for prefix in "${pop_map_prefixes[@]}"; do
    found=false
    for item in "${fq_files[@]}"; do
        if [[ "$item" == "$prefix"* ]]; then
            found=true
            break
        fi
    done
    if [[ "$found" == false ]]; then
        missing+=("$prefix")
    fi
done

if [[ ${#missing[@]} -eq 0 ]]; then
    echo "All prefixes from $POP_MAP have accompanying fastq files. Continuing."
else
    echo "The following prefixes are missing from $INPUT_DIR:"
    printf '%s\n' "${missing[@]}"
    echo "Please fix either the population map text file, or the fastq files. exiting."
    exit 1
fi


echo $scripts_dir

mkdir -p ${OUTPUT_DIR}/slurm_logs

######
## CHECK WHETHER SOME STEPS HAVE ALREADY COMPLETED
######


### check if gbstrim is already done
run_gbstrim=TRUE
gbstrim_done_files=($(find ${OUTPUT_DIR}/trimmed_fastqs -maxdepth 1 -type f -name "*.DONE" -printf "%f\n"))
n_gbstrim_done_files="${#gbstrim_done_files[@]}"
if [ "$n_gbstrim_done_files" == "$n_files" ]; then
    echo "$n_files .DONE files found in ${OUTPUT_DIR}/trimmed_fastq, skipping trimming..."
    run_gbstrim=FALSE
fi

### check if bwa_mapping is already done
run_bwa_mapping=TRUE
bwa_mapping_done_files=($(find ${OUTPUT_DIR}/bams -maxdepth 1 -type f -name "*.DONE" -printf "%f\n"))
n_bwa_mapping_done_files="${#bwa_mapping_done_files[@]}"
if [ "$n_bwa_mapping_done_files" == "$n_files" ]; then
    echo "$n_files .DONE files found in ${OUTPUT_DIR}/bams, skipping mapping..."
    run_bwa_mapping=FALSE
fi

### check if stacks is done
run_stacks=TRUE
stacks_done_file=($(find ${OUTPUT_DIR}/stacks -maxdepth 1 -type f -name "*.DONE" -printf "%f\n"))
n_stacks_done_file="${#stacks_done_file[@]}"
if [ "$n_stacks_done_file" == "1" ]; then
    echo "stacks .DONE file found in ${OUTPUT_DIR}/stacks, skipping stacks calculation..."
    run_stacks=FALSE
fi


#######
#  Run Actual Pipeline
#######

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
if [ "$run_bwa_mapping" == "TRUE" ]; then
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
fi


# submit calc_bam_stats_and_run_stacks.sbatch with a dependency only if bwa_mapping.sbatch was run
if [ "$run_stacks" == "TRUE" ]; then
    if [ "$run_bwa_mapping" == "TRUE" ]; then
    
        stacks_job_id=$(sbatch -o "${OUTPUT_DIR}/slurm_logs/stacks_%j.out" \
                    -e "${OUTPUT_DIR}/slurm_logs/stacks_%j.err" \
                    --mail-user "$user_email" \
                    --dependency=afterok:$mapping_job_id \
                    ${scripts_dir}/calc_bam_stats_and_run_stacks.sbatch ${OUTPUT_DIR} ${POP_MAP})
        stacks_job_id=$(echo "$stacks_job_id" | awk '{print $4}')
        echo "stacks job submitted as $stacks_job_id, with dependency on bwa_mapping job"
    else
        stacks_job_id=$(sbatch -o "${OUTPUT_DIR}/slurm_logs/stacks_%j.out" \
                    -e "${OUTPUT_DIR}/slurm_logs/stacks_%j.err" \
                    --mail-user "$user_email" \
                    ${scripts_dir}/calc_bam_stats_and_run_stacks.sbatch ${OUTPUT_DIR} ${POP_MAP})
        stacks_job_id=$(echo "$stacks_job_id" | awk '{print $4}')
        echo "stacks job submitted as $stacks_job_id"
    fi
fi

# submit radpainter.sbatch with a dependency only if calc_bam_stats_and_run_stacks.sbatch was run
if [ "$run_stacks" == "TRUE" ]; then
        radpainter_job_id=$(sbatch -o "${OUTPUT_DIR}/slurm_logs/radpainter_%j.out" \
                    -e "${OUTPUT_DIR}/slurm_logs/radpainter_%j.err" \
                    --mail-user "$user_email" \
                    --dependency=afterok:$stacks_job_id \
                    ${scripts_dir}/radpainter.sbatch ${OUTPUT_DIR})
        radpainter_job_id=$(echo "$radpainter_job_id" | awk '{print $4}')
        echo "radpainter job submitted as $radpainter_job_id, with dependency on stacks job"
    else
        radpainter_job_id=$(sbatch -o "${OUTPUT_DIR}/slurm_logs/radpainter_%j.out" \
                    -e "${OUTPUT_DIR}/slurm_logs/radpainter_%j.err" \
                    --mail-user "$user_email" \
                    ${scripts_dir}/radpainter.sbatch ${OUTPUT_DIR})
        radpainter_job_id=$(echo "$radpainter_job_id" | awk '{print $4}')
        echo "radpainter job submitted as $radpainter_job_id"
    fi