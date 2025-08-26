#!/bin/bash

source /venv/main/bin/activate
A1111_DIR=${WORKSPACE}/stable-diffusion-webui

# Additional system packages
APT_PACKAGES=(
    "libgl1"
    "libglib2.0-0"
    "ffmpeg"
    "libsm6"
    "libxext6"
)

# Python packages
PIP_PACKAGES=(
    "torch"
    "torchvision"
    "torchaudio"
    "--index-url"
    "https://download.pytorch.org/whl/cu118"
)

# Extensions to install
EXTENSIONS=(
    "https://github.com/Mikubill/sd-webui-controlnet.git"
    "https://github.com/Coyote-A/ultimate-upscale-for-automatic1111.git"
)

# Main SDXL models
CHECKPOINT_MODELS=(
    "https://civitai.com/api/download/models/1759168"
)

# LoRA models
LORA_MODELS=(
    "https://civitai.com/api/download/models/135867"  # Detail-Tweaker-SDXL
    "https://civitai.com/api/download/models/551510"  # Interior-Design-Universal SDXL
)

# ControlNet models
CONTROLNET_MODELS=(
    "https://huggingface.co/xinsir/controlnet-union-sdxl-1.0/resolve/main/diffusion_pytorch_model.safetensors"  # Union SDXL
    "https://huggingface.co/h94/IP-Adapter/resolve/main/sdxl_models/ip-adapter_sdxl_vit-h.safetensors"  # IP-Adapter Plus
)

# Upscaler models for DAT directory
DAT_MODELS=(
    "https://huggingface.co/Phips/4xRealWebPhoto_v4_dat2/resolve/main/4xRealWebPhoto_v4_dat2.safetensors"
)

UNET_MODELS=()
VAE_MODELS=()
ESRGAN_MODELS=(
    "https://huggingface.co/uwg/upscaler/resolve/main/ESRGAN/4x_NMKD-Siax_200k.pth"
)

### DO NOT EDIT BELOW HERE UNLESS YOU KNOW WHAT YOU ARE DOING ###

function provisioning_start() {
    provisioning_print_header
    provisioning_get_apt_packages
    provisioning_get_extensions
    provisioning_get_pip_packages
    
    # Create all necessary directories
    mkdir -p "${A1111_DIR}/models/Stable-diffusion"
    mkdir -p "${A1111_DIR}/models/Lora"
    mkdir -p "${A1111_DIR}/models/ControlNet"
    mkdir -p "${A1111_DIR}/models/DAT"
    mkdir -p "${A1111_DIR}/models/ESRGAN"
    
    # Download models
    provisioning_get_files \
        "${A1111_DIR}/models/Stable-diffusion" \
        "${CHECKPOINT_MODELS[@]}"
    
    provisioning_get_files \
        "${A1111_DIR}/models/Lora" \
        "${LORA_MODELS[@]}"
    
    provisioning_get_files \
        "${A1111_DIR}/models/ControlNet" \
        "${CONTROLNET_MODELS[@]}"
    
    provisioning_get_files \
        "${A1111_DIR}/models/DAT" \
        "${DAT_MODELS[@]}"
    
    provisioning_get_files \
        "${A1111_DIR}/models/ESRGAN" \
        "${ESRGAN_MODELS[@]}"
    
    # Avoid git errors because we run as root but files are owned by 'user'
    export GIT_CONFIG_GLOBAL=/tmp/temporary-git-config
    git config --file $GIT_CONFIG_GLOBAL --add safe.directory '*'

    # Start and exit because webui will probably require a restart
    cd "${A1111_DIR}"
    LD_PRELOAD=libtcmalloc_minimal.so.4 \
        python launch.py \
            --skip-python-version-check \
            --no-download-sd-model \
            --do-not-download-clip \
            --no-half \
            --port 11404 \
            --exit

    provisioning_print_end
}

function provisioning_get_apt_packages() {
    if [[ -n $APT_PACKAGES ]]; then
            sudo $APT_INSTALL ${APT_PACKAGES[@]}
    fi
}

function provisioning_get_pip_packages() {
    if [[ -n $PIP_PACKAGES ]]; then
            pip install --upgrade pip
            pip install --no-cache-dir ${PIP_PACKAGES[@]}
    fi
}

function provisioning_get_extensions() {
    for repo in "${EXTENSIONS[@]}"; do
        dir="${repo##*/}"
        dir="${dir%.git}"  # Remove .git suffix if present
        path="${A1111_DIR}/extensions/${dir}"
        if [[ ! -d $path ]]; then
            printf "Downloading extension: %s...\n" "${repo}"
            git clone "${repo}" "${path}" --recursive
        fi
    done
}

function provisioning_get_files() {
    if [[ -z $2 ]]; then return 1; fi
    
    dir="$1"
    mkdir -p "$dir"
    shift
    arr=("$@")
    printf "Downloading %s model(s) to %s...\n" "${#arr[@]}" "$dir"
    for url in "${arr[@]}"; do
        printf "Downloading: %s\n" "${url}"
        provisioning_download "${url}" "${dir}"
        printf "\n"
    done
}

function provisioning_print_header() {
    printf "\n##############################################\n#                                            #\n#          Provisioning container            #\n#                                            #\n#         This will take some time           #\n#                                            #\n# Your container will be ready on completion #\n#                                            #\n##############################################\n\n"
}

function provisioning_print_end() {
    printf "\nProvisioning complete:  Application will start now\n\n"
}

function provisioning_has_valid_hf_token() {
    [[ -n "$HF_TOKEN" ]] || return 1
    url="https://huggingface.co/api/whoami-v2"

    response=$(curl -o /dev/null -s -w "%{http_code}" -X GET "$url" \
        -H "Authorization: Bearer $HF_TOKEN" \
        -H "Content-Type: application/json")

    if [ "$response" -eq 200 ]; then
        return 0
    else
        return 1
    fi
}

function provisioning_has_valid_civitai_token() {
    [[ -n "$CIVITAI_TOKEN" ]] || return 1
    url="https://civitai.com/api/v1/models?hidden=1&limit=1"

    response=$(curl -o /dev/null -s -w "%{http_code}" -X GET "$url" \
        -H "Authorization: Bearer $CIVITAI_TOKEN" \
        -H "Content-Type: application/json")

    if [ "$response" -eq 200 ]; then
        return 0
    else
        return 1
    fi
}

function provisioning_download() {
    if [[ -n $HF_TOKEN && $1 =~ ^https://([a-zA-Z0-9_-]+\.)?huggingface\.co(/|$|\?) ]]; then
        auth_token="$HF_TOKEN"
    elif 
        [[ -n $CIVITAI_TOKEN && $1 =~ ^https://([a-zA-Z0-9_-]+\.)?civitai\.com(/|$|\?) ]]; then
        auth_token="$CIVITAI_TOKEN"
    fi
    if [[ -n $auth_token ]];then
        wget --header="Authorization: Bearer $auth_token" -qnc --content-disposition --show-progress -e dotbytes="${3:-4M}" -P "$2" "$1"
    else
        wget -qnc --content-disposition --show-progress -e dotbytes="${3:-4M}" -P "$2" "$1"
    fi
}

# Allow user to disable provisioning if they started with a script they didn't want
if [[ ! -f /.noprovisioning ]]; then
    provisioning_start
fi
