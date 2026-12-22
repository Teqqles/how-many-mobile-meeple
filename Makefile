generate_all:   generate_about_data generate_fat_apk generate_split_apk generate_appbundle generate_web

generate_fat_apk:
	@echo "Building Amazon Appstore deployable..."
	flutter build apk

generate_split_apk:
	@echo "Building Github references deployable..."
	flutter build apk --split-per-abi

generate_appbundle:
	@echo "Building Play store deployable..."
	flutter build appbundle

generate_web:
	@echo "Creating Web deployment"
	flutter build web
	python scripts/version_web_build.py build/web

# The code under js/<hash>/ never changes at a given path, so browsers may keep it.
# Everything else, index.html above all, must be checked for a newer copy.
upload_web:
	aws s3 cp ./build/web/js s3://www.howmanymeeple.com/js --recursive --cache-control "public, max-age=31536000, immutable" --profile howmanymeeple
	aws s3 cp ./build/web s3://www.howmanymeeple.com --recursive --exclude "js/*" --exclude "config.local.json" --exclude "config.local.json.bak" --cache-control "no-cache" --profile howmanymeeple

generate_about_data:
	@python scripts/generate_about_data.py

clean:
	flutter clean