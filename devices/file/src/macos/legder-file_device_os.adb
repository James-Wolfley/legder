--  macOS bodies for Legder.File_Device_OS. Values are the ones in
--  <sys/errno.h>, <sys/fcntl.h> and <sys/file.h> on Darwin.
--
--  On macOS, fsync only hands the data to the drive, which may keep it
--  in its own volatile cache. fcntl (F_FULLFSYNC) asks the drive to
--  flush that cache too, so it is the call that means "on stable
--  storage" for the storage contract. File_Sync never falls back to a
--  plain fsync: if F_FULLFSYNC fails, the sync fails.

with Interfaces.C;  use Interfaces.C;
with GNAT.OS_Lib;   use GNAT.OS_Lib;

package body Legder.File_Device_OS with SPARK_Mode => Off is

   pragma Compile_Time_Error
     (long'Size /= 64, "macOS file device requires 64-bit C long");

   EINTR       : constant Integer := 4;
   EINVAL      : constant Integer := 22;
   EWOULDBLOCK : constant Integer := 35;   --  EAGAIN on Darwin
   ENOTSUP     : constant Integer := 45;
   LOCK_EX_NB  : constant int := 6;        --  LOCK_EX (2) or LOCK_NB (4)
   F_FULLFSYNC : constant int := 51;

   function Fsync (FD : int) return int
     with Import, Convention => C, External_Name => "fsync";

   function Fcntl (FD : int; Cmd : int) return int
     with Import, Convention => C, External_Name => "fcntl";
   --  F_FULLFSYNC takes no third argument, so only the two fixed
   --  parameters of the variadic C function are passed.

   function Flock (FD : int; Operation : int) return int
     with Import, Convention => C, External_Name => "flock";

   function Pread
     (FD : int; Buffer : System.Address; Length : size_t; Offset : long)
      return long
     with Import, Convention => C, External_Name => "pread";

   function Pwrite
     (FD : int; Buffer : System.Address; Length : size_t; Offset : long)
      return long
     with Import, Convention => C, External_Name => "pwrite";

   function Full_Sync (FD : int) return int;
   --  fcntl (FD, F_FULLFSYNC), retried on EINTR. Returns 0 or -1.

   function Full_Sync (FD : int) return int is
      R : int;
   begin
      loop
         R := Fcntl (FD, F_FULLFSYNC);
         exit when R /= -1 or else Errno /= EINTR;
      end loop;
      return R;
   end Full_Sync;

   function File_Sync (FD : File_Descriptor) return Boolean is
   begin
      return Full_Sync (int (FD)) /= -1;
   end File_Sync;

   function Lock (FD : File_Descriptor) return Lock_Result is
      R : int;
   begin
      loop
         R := Flock (int (FD), LOCK_EX_NB);
         exit when R = 0 or else Errno /= EINTR;
      end loop;
      if R = 0 then
         return Locked;
      elsif Errno = EWOULDBLOCK then
         return Busy;
      else
         return Failed;
      end if;
   end Lock;

   function Sync_Directory (Path : String) return Boolean is
      Dir : constant File_Descriptor := Open_Read (Path, Binary);
      R   : int;
      Ok  : Boolean;
   begin
      if Dir = Invalid_FD then
         return False;
      end if;
      R := Full_Sync (int (Dir));
      if R = -1 and then (Errno = ENOTSUP or else Errno = EINVAL) then
         --  Some file systems refuse F_FULLFSYNC on a directory. The
         --  entry is then confirmed as far as fsync can confirm it.
         loop
            R := Fsync (int (Dir));
            exit when R = 0 or else Errno /= EINTR;
         end loop;
      end if;
      Ok := R /= -1;   --  before Close, which may change Errno
      Close (Dir);
      return Ok;
   end Sync_Directory;

   function Read_At
     (FD     : File_Descriptor;
      Buffer : System.Address;
      Length : Natural;
      Offset : Long_Integer) return Integer
   is
      N : long;
   begin
      loop
         N := Pread (int (FD), Buffer, size_t (Length), long (Offset));
         exit when N >= 0 or else Errno /= EINTR;
      end loop;
      if N < 0 then
         return -1;
      end if;
      return Integer (N);
   end Read_At;

   function Write_At
     (FD     : File_Descriptor;
      Buffer : System.Address;
      Length : Natural;
      Offset : Long_Integer) return Integer
   is
      N : long;
   begin
      loop
         N := Pwrite (int (FD), Buffer, size_t (Length), long (Offset));
         exit when N >= 0 or else Errno /= EINTR;
      end loop;
      if N < 0 then
         return -1;
      end if;
      return Integer (N);
   end Write_At;

end Legder.File_Device_OS;
