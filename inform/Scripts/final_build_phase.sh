# Note: 
#   This is the final build phase.
#   This action is in the Build Phases of the Inform TARGET.

# A step that fails stops the build, rather than leaving an app that's missing something or isn't signed
set -e

#########################################################################################
# Make directory for Inform 6 resources
#########################################################################################
echo "****** Make directory for Inform 6 resources ******"
mkdir -p "${TARGET_BUILD_DIR}/${CONTENTS_FOLDER_PATH}/Resources/Library/6.11"

#########################################################################################
# Run the compiler injection script
#########################################################################################
echo "****** Run the compiler injection script ******"
. "${PROJECT_DIR}/Scripts/compiler_injection.sh"

#########################################################################################
# Copy Inform 6 resources
#########################################################################################
echo "****** Copy Inform 6 library resources ******"

cp -f "${SRCROOT}/Library/lib611/"*.h "${TARGET_BUILD_DIR}/${CONTENTS_FOLDER_PATH}/Resources/Library/6.11"
printf "6.11" >"${TARGET_BUILD_DIR}/${CONTENTS_FOLDER_PATH}/Resources/Library/Standard"


#########################################################################################
# Code sign executables
#########################################################################################
echo "****** Code sign executables ******"

if [ -n "${CODE_SIGN_IDENTITY}" ]; then
    export CODESIGN_ALLOCATE=/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/codesign_allocate

    # Signs one executable. A function rather than a command in a string, which had to be split into words again
    # with eval, and split a path with a space in it too. The arguments are as they were.
    # "Sign to Run Locally" uses identity "-" (ad-hoc). Hardened-runtime flags are not used then.
    sign() {
        if [ "${CODE_SIGN_IDENTITY}" = "-" ]; then
            /usr/bin/codesign --force --sign - "$1"
        else
            /usr/bin/codesign --timestamp --options=runtime --force --sign "${CODE_SIGN_IDENTITY}" --identifier com.inform7.inform-compiler --entitlements "${PROJECT_DIR}/Inform-inherit.entitlements" "$1"
        fi
    }

    echo "Signing Identity: ${CODE_SIGN_IDENTITY}"

# The frameworks are signed when they are copied into the app (Copy Frameworks build phase), so commented out:
#    sign "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/GlkClient.framework/Versions/A/GlkClient"
#    sign "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/GlkView.framework/Versions/A/GlkView"
#    sign "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/ZoomView.framework/Versions/A/ZoomView"

    # ZoomServer is nested inside ZoomView.framework, so it isn't re-signed when the framework is
    # copied, and the Zoom project only signs it to run locally. Sign it here, then re-sign the
    # framework (keeping its identifier, entitlements and flags) so its seal covers the new signature.
    ZOOMVIEW_FRAMEWORK="${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/ZoomView.framework/Versions/A"
    sign "${ZOOMVIEW_FRAMEWORK}/Resources/ZoomServer"
    /usr/bin/codesign --timestamp --force --sign "${CODE_SIGN_IDENTITY}" --preserve-metadata=identifier,entitlements,flags "${ZOOMVIEW_FRAMEWORK}"

    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/git-client"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/glulxe-client"

#    sign "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/libdumb.a"
    sign "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/libogg.a"
#    sign "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/libvorbis.a"
#    sign "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/libvorbisfile.a"

    # Sign latest executables
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/inform6"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/intest"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/cBlorb"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/ni"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/inbuild"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/glulxe"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/dumb-frotz"

    # Sign retrospective executables
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/6L02/cBlorb"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/6L02/ni"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/6L38/cBlorb"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/6L38/ni"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/6M62/cBlorb"
    sign "${BUILT_PRODUCTS_DIR}/${EXECUTABLE_FOLDER_PATH}/6M62/ni"

    echo "Signed!"
else
    echo "No code signing identity found!"
fi

echo "*** Done! ***"
