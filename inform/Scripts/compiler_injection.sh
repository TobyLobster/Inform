#
# Copies resources to target build.
# Executed as part of the 'final_build_phase.sh' script.
#

# Some executables and resources for the app originate from the core of Graham Nelson's Inform.
# If INFORM_CORE_UPDATE is YES and the INFORM_CORE_DIR directory exists, these resources are built
# and copied into the TempStagingArea. Both settings come from Config/Inform.xcconfig, and can be
# overridden in Config/Local.xcconfig.
# Resources from TempStagingArea are copied into the StagingArea proper as needed.
# The StagingArea files are then copied to the target build.
export INFORM_CORE="${INFORM_CORE_DIR}"
export INFORM_APP_DIR="${TARGET_BUILD_DIR}"
export STAGING_AREA="${SRCROOT}/StagingArea/Contents"
export TEMP_STAGING_AREA="${SRCROOT}/TempStagingArea/Contents"
export RESOURCE_AREA="${SRCROOT}/Resources"

# Create useful shortcut to App. Not used here, but used when running Distribution/build-dist.sh
# (which creates a DMG file for distribution outside the MAS) to find the Inform App
if [ "${INFORM_APP_SYMLINK}" = "YES" ]; then
    ln -sf "${INFORM_APP_DIR}/Inform.app" "${SRCROOT}/.."
fi

#
# If requested, and Inform Core exists, get resources from there and put them in the StagingArea
#
if [ "${INFORM_CORE_UPDATE}" != "YES" ]; then
    echo "Skipping Inform Core update (INFORM_CORE_UPDATE is not YES)"
elif [ ! -d "${INFORM_CORE}" ]; then
    echo "warning: INFORM_CORE_UPDATE is YES but Inform Core was not found at '${INFORM_CORE}'"
else
    echo Copy resources to StagingArea - started

    cd "${INFORM_CORE}/.."

    echo INFORM_APP_DIR = $INFORM_APP_DIR
    echo INFORM_CORE = $INFORM_CORE
    pwd

    # (If any following commands returns a non-zero result, the build stops: final_build_phase.sh sets that)

    # If we have not already built Inform into our app (e.g. on a clean build), we clean out
    # the staging area, and (further down) run 'make force' on Inform to ensure everything is
    # copied fresh.
    # Otherwise we do a regular 'make all' on Inform (which is quicker to execute).
    TESTFILE="${INFORM_APP_DIR}/${CONTENTS_FOLDER_PATH}/MacOS/ni"
    echo "$TESTFILE"
    if [ -f "$TESTFILE" ];
    then
        # Do nothing
        :
    else
        # Clean build
        if [ -d "${TEMP_STAGING_AREA}" ]; then
            find "${TEMP_STAGING_AREA}" -mindepth 1 -delete
        fi
    fi

    # Make directories in TempStagingArea
    mkdir -p "${TEMP_STAGING_AREA}/MacOS"
    mkdir -p "${TEMP_STAGING_AREA}/Resources"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/Internal"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/Internal/Languages"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/Internal/Languages/English"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/Internal/Languages/French"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/Internal/Languages/German"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/Internal/Languages/Italian"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/Internal/Languages/Spanish"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/Internal/Languages/Swedish"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/Internal/Miscellany"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/English.lproj"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/en.lproj"
    mkdir -p "${TEMP_STAGING_AREA}/Resources/map_icons"

    # Build Inform Core. This also copies the interpreters for testing extensions into the
    # TempStagingArea, and GLULXENAME gives the Glulx one the name the app uses. (Both are
    # replaced further down by builds for both architectures.)
    if [ -f "$TESTFILE" ];
    then
        # Incremental build
        echo 'make all'
        make all GLULXENAME=glulxe
    else
        echo 'make force'
        make force GLULXENAME=glulxe
    fi

    cd "${INFORM_CORE}"

    # Make Inform Core build the retrospective executable (and other resource) files
    rm -f retrospective/6L02/*.o
    rm -f retrospective/6L02/cBlorb
    rm -f retrospective/6L02/ni

    rm -f retrospective/6L38/*.o
    rm -f retrospective/6L38/cBlorb
    rm -f retrospective/6L38/ni

    rm -f retrospective/6M62/*.o
    rm -f retrospective/6M62/cBlorb
    rm -f retrospective/6M62/ni

    make -f retrospective/makefile

    #
    # Copy resources from Inform Core into the StagingArea
    #
    set -x

    cp -fr "${INFORM_CORE}/resources/App HTML/"                                 "${TEMP_STAGING_AREA}/Resources/"
    # Inform Core doesn't remove the documentation's pages from earlier builds, so leave out those it no longer writes
    "${SRCROOT}/Scripts/remove_old_documentation.sh" "${TEMP_STAGING_AREA}/Resources/en.lproj"

    cp -f "${INFORM_CORE}/resources/Imagery/app_images/blurbfile.icns"          "${STAGING_AREA}/Resources/App/Icons/blurbfile.icns"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/i6file.icns"             "${STAGING_AREA}/Resources/App/Icons/i6file.icns"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/i7file.icns"             "${STAGING_AREA}/Resources/App/Icons/i7file.icns"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/i7xfile.icns"            "${STAGING_AREA}/Resources/App/Icons/i7xfile.icns"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/inffile.icns"            "${STAGING_AREA}/Resources/App/Icons/inffile.icns"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/inform.icns"             "${STAGING_AREA}/Resources/App/Icons/inform.icns"

    cp -f "${INFORM_CORE}/resources/Imagery/app_images/informfile.icns"         "${STAGING_AREA}/Resources/App/Icons/informfile.icns"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/materialsfile.icns"      "${STAGING_AREA}/Resources/App/Icons/materialsfile.icns"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/nifile.icns"             "${STAGING_AREA}/Resources/App/Icons/nifile.icns"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/skeinfile.icns"          "${STAGING_AREA}/Resources/App/Icons/skeinfile.icns"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/MaterialsDiagram.png"    "${STAGING_AREA}/Resources/en.lproj/MaterialsDiagram.png"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/Welcome Banner.png"      "${STAGING_AREA}/Resources/Welcome Banner.png"
    cp -f "${INFORM_CORE}/resources/Imagery/app_images/Welcome Banner@2x.png"   "${STAGING_AREA}/Resources/Welcome Banner@2x.png"

    # Copy retrospective files
    cp -f "${INFORM_CORE}/retrospective/retrospective.txt"                      "${STAGING_AREA}/Resources/App/Compilers/retrospective.txt"

    # Copy retrospective executable files
    cp -f "${INFORM_CORE}/retrospective/6L02/cBlorb"                            "${STAGING_AREA}/MacOS/6L02/cBlorb"
    cp -f "${INFORM_CORE}/retrospective/6L02/ni"                                "${STAGING_AREA}/MacOS/6L02/ni"
    cp -f "${INFORM_CORE}/retrospective/6L38/cBlorb"                            "${STAGING_AREA}/MacOS/6L38/cBlorb"
    cp -f "${INFORM_CORE}/retrospective/6L38/ni"                                "${STAGING_AREA}/MacOS/6L38/ni"
    cp -f "${INFORM_CORE}/retrospective/6M62/cBlorb"                            "${STAGING_AREA}/MacOS/6M62/cBlorb"
    cp -f "${INFORM_CORE}/retrospective/6M62/ni"                                "${STAGING_AREA}/MacOS/6M62/ni"

    # Copy retrospective resource files
    cp -rf "${INFORM_CORE}/retrospective/6L02/Extensions"                       "${STAGING_AREA}/Resources/retrospective/6L02"
    # cp -rf "${INFORM_CORE}/retrospective/6L02/I6T/"                             "${STAGING_AREA}/Resources/retrospective/6L02/Extensions/Reserved/"
    cp -rf "${INFORM_CORE}/retrospective/6L38/Internal/"                        "${STAGING_AREA}/Resources/retrospective/6L38"
    cp -rf "${INFORM_CORE}/retrospective/6M62/Internal/"                        "${STAGING_AREA}/Resources/retrospective/6M62"

    # Copy epubs here too...
    #cp -f "${INFORM_CORE}/resources/Documentation/Inform - A Design System for Interactive Fiction.epub" "${STAGING_AREA}/Resources/en.lproj/Inform - A Design System for Interactive Fiction.epub"
    #cp -f "${INFORM_CORE}/resources/Changes/Changes to Inform.epub"             "${STAGING_AREA}/Resources/en.lproj/Changes to Inform.epub"

    # Build the interpreter executables (for testing extensions) for both architectures here...
    # Inform Core's 'make all' and 'make force' don't build them (only its tests do), and builds
    # glulxe for this Mac's architecture only.
    # They are built from copies of the sources, leaving Inform Core's own builds alone, with the
    # options Inform Core uses but with warnings off (Xcode would list them with the app's).
    ASSISTANTS="${INFORM_CORE}/inform6/Tests/Assistants"
    INTERPRETERS_BUILD="${TARGET_TEMP_DIR}/Interpreters"
    for ARCH in x86_64 arm64; do
        rm -rf "${INTERPRETERS_BUILD}/${ARCH}"
        mkdir -p "${INTERPRETERS_BUILD}/${ARCH}/dumb-frotz"
        cp "${ASSISTANTS}/dumb-frotz/"*.[ch]                                        "${INTERPRETERS_BUILD}/${ARCH}/dumb-frotz/"
        cp -R "${ASSISTANTS}/dumb-glulx"                                            "${INTERPRETERS_BUILD}/${ARCH}/"

        (cd "${INTERPRETERS_BUILD}/${ARCH}/dumb-frotz" && cc -arch ${ARCH} -std=c99 -g -w -Wno-implicit-int -o dumb-frotz *.c)
        make -C "${INTERPRETERS_BUILD}/${ARCH}/dumb-glulx/cheapglk" clean
        make -C "${INTERPRETERS_BUILD}/${ARCH}/dumb-glulx/cheapglk" CC="cc -arch ${ARCH}" OPTIONS="-g -w"
        make -C "${INTERPRETERS_BUILD}/${ARCH}/dumb-glulx/glulxe" clean
        make -C "${INTERPRETERS_BUILD}/${ARCH}/dumb-glulx/glulxe" CC="cc -arch ${ARCH}" OPTIONS="-g -w -DOS_STDC"
    done
    lipo -create -output "${TEMP_STAGING_AREA}/MacOS/dumb-frotz" "${INTERPRETERS_BUILD}/x86_64/dumb-frotz/dumb-frotz" "${INTERPRETERS_BUILD}/arm64/dumb-frotz/dumb-frotz"
    lipo -create -output "${TEMP_STAGING_AREA}/MacOS/glulxe" "${INTERPRETERS_BUILD}/x86_64/dumb-glulx/glulxe/glulxe" "${INTERPRETERS_BUILD}/arm64/dumb-glulx/glulxe/glulxe"

    # Replace the documentation in StagingArea with the latest from TempStagingArea
    rm -f "${STAGING_AREA}/Resources/en.lproj/"*
    mv -f "${TEMP_STAGING_AREA}/Resources/en.lproj/"*                           "${STAGING_AREA}/Resources/en.lproj/"

    rm -f "${STAGING_AREA}/Resources/map_icons/"*
    mv -f "${TEMP_STAGING_AREA}/Resources/map_icons/"*                          "${STAGING_AREA}/Resources/map_icons/"
    rm -f "${STAGING_AREA}/Resources/outcome_images/"*
    mv -f "${TEMP_STAGING_AREA}/Resources/outcome_images/"*                     "${STAGING_AREA}/Resources/outcome_images/"
    rm -f "${STAGING_AREA}/Resources/scene_icons/"*
    mv -f "${TEMP_STAGING_AREA}/Resources/scene_icons/"*                        "${STAGING_AREA}/Resources/scene_icons/"
    rm -f "${STAGING_AREA}/Resources/doc_images/"*
    mv -f "${TEMP_STAGING_AREA}/Resources/doc_images/"*                         "${STAGING_AREA}/Resources/doc_images/"
    rm -f "${STAGING_AREA}/Resources/bg_images/"*
    mv -f "${TEMP_STAGING_AREA}/Resources/bg_images/"*                          "${STAGING_AREA}/Resources/bg_images/"

    mv -f "${TEMP_STAGING_AREA}/Resources/Welcome Background.png"               "${STAGING_AREA}/Resources/Welcome Background.png"

    rm -rf "${STAGING_AREA}/Resources/Internal/"
    mv -f "${TEMP_STAGING_AREA}/Resources/Internal/"                            "${STAGING_AREA}/Resources/Internal/"

    # Move the LATEST version exes to the standard place in the StagingArea
    mv -f "${TEMP_STAGING_AREA}/MacOS/"*                                        "${STAGING_AREA}/MacOS/"

    echo Copy resources to StagingArea - done
fi

# Copy the 404 page to be displayed when the public library is not accessible
# (e.g. because internet connection is down) from the app resources into the staging area.
# This is an 'odd man out' being locally stored in Resources/en.lproj/pl404-macos.html
# and copied into the StagingArea, overwriting the generic, old Inform Core version.
cp -f "${RESOURCE_AREA}/en.lproj/pl404-macos.html"                              "${STAGING_AREA}/Resources/en.lproj/pl404.html"

#
# Remove any "resource fork, Finder information, or similar detritus", otherwise it won't CodeSign
#
echo Remove resource fork and other metadata - start
find "${SRCROOT}/StagingArea/Contents" -type f -print0 | xargs -0 chmod u+rw
find "${SRCROOT}/StagingArea/Contents" -type f -print0 | xargs -0 xattr -c
echo Remove resource fork and other metadata - done

#
# Copy all resources from the StagingArea to the target build Inform.app
#
echo Copy resources from StagingArea - start

# Remove the app's Internal folder first, because the copy doesn't remove files that Inform Core
# no longer has, and Inform finds anything left there (such as old kits) when compiling a project.
rm -rf "${INFORM_APP_DIR}/Inform.app/Contents/Resources/Internal"
cp -rf "${STAGING_AREA}" "${INFORM_APP_DIR}/Inform.app"

# For the same reason, remove pages of the documentation that Inform Core no longer writes, which earlier builds may
# have put in the app.
"${SRCROOT}/Scripts/remove_old_documentation.sh" "${INFORM_APP_DIR}/Inform.app/Contents/Resources/en.lproj" || exit 1

# Make the kit binaries newer than their sources, or compiling a project tries to rebuild the kits
# inside the app, which fails where the app can't be written (signed, or sandboxed). Inform Core
# doesn't protect kits inside its extensions from being rebuilt, and the copy above gives their
# sources and binaries the same timestamps.
KIT_BINARY_TIME=$(date -v+1S +%Y%m%d%H%M.%S)
find "${INFORM_APP_DIR}/Inform.app/Contents/Resources/Internal" -name "*.interb" -exec touch -t "${KIT_BINARY_TIME}" {} +

# Record the version of Inform Core in the app (such as 10.2.0), taken from its ni. The app shows it
# in the toolbar, and uses it to choose the compiler for a project's language version.
INFORM_CORE_VERSION=$("${INFORM_APP_DIR}/Inform.app/Contents/MacOS/ni" -version | sed -n "s/^inform7 version \([0-9.]*\).*/\1/p")
if [ -z "${INFORM_CORE_VERSION}" ]; then
    echo "error: Couldn't read the version of Inform Core from ni"
    exit 1
fi
printf "%s" "${INFORM_CORE_VERSION}" > "${INFORM_APP_DIR}/Inform.app/Contents/Resources/InformCoreVersion.txt"

# Set the Get Info string (which the Skein also records as its generator) from the versions of the
# app, Inform 6 and Inform Core, such as "Inform version 1.84/6.45/10.2.0". The strings file is
# made a binary property list first, because plutil can't write the text format Xcode copies.
APP_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "${INFOPLIST_FILE}")
INFORM6_VERSION=$("${INFORM_APP_DIR}/Inform.app/Contents/MacOS/inform6" -V | sed -n "s/^Inform \([0-9.]*\) .*/\1/p")
if [ -z "${APP_VERSION}" ] || [ -z "${INFORM6_VERSION}" ]; then
    echo "error: Couldn't read the version of the app or of Inform 6"
    exit 1
fi
INFO_PLIST_STRINGS="${INFORM_APP_DIR}/Inform.app/Contents/Resources/en.lproj/InfoPlist.strings"
if ! plutil -convert binary1 "${INFO_PLIST_STRINGS}" ||
   ! plutil -replace CFBundleGetInfoString -string "Inform version ${APP_VERSION}/${INFORM6_VERSION}/${INFORM_CORE_VERSION}" "${INFO_PLIST_STRINGS}"; then
    echo "error: Couldn't set the Get Info string in InfoPlist.strings"
    exit 1
fi

# Add symbolic links to the I6T folder
#ln -sf "${INFORM_APP_DIR}/Inform.app/Contents/Resources/Internal/I6T"       "${INFORM_APP_DIR}/Inform.app/Contents/Resources/retrospective/6L02/I6T"
#ln -sf "${INFORM_APP_DIR}/Inform.app/Contents/Resources/Internal/I6T"       "${INFORM_APP_DIR}/Inform.app/Contents/Resources/retrospective/6L38/I6T"
#ln -sf "${INFORM_APP_DIR}/Inform.app/Contents/Resources/Internal/I6T"       "${INFORM_APP_DIR}/Inform.app/Contents/Resources/retrospective/6M62/I6T"
echo Copy resources from StagingArea - done
