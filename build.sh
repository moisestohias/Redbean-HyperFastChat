#!/bin/bash
if [ ! -f "redbean.com" ]; then
  wget -qO redbean.com https://redbean.dev/redbean-3.0.0.com || {
    echo "Coudn't find neither able to download redbean.com Download failed. Exiting." >&2
    exit 1
  }
fi

cp redbean.com app
chmod +x app
# Add all files in current directory to the zip (redbean executable)
# excluding the zip itself and hidden git files
zip -r app . -x "app" -x "redbean.com" -x ".git*" -x "build.sh"
echo "Built app"
