.PHONY: build test

build:
	xcodebuild -project Countdown.xcodeproj -scheme Countdown -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build

test:
	xcodebuild -project Countdown.xcodeproj -scheme Countdown -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO test
