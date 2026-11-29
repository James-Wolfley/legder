--  Selected when LEGDER_OS is not linux, windows or macos.

package body Legder.File_Device_OS with SPARK_Mode => Off is

   pragma Compile_Time_Error
     (True, "Legder.File_Device supports only Linux, Windows and macOS;"
            & " build with -XLEGDER_OS=linux, windows or macos");

end Legder.File_Device_OS;
