/* clamdtest.cmd - talk to clamd over TCP and show the raw replies         */
/*                                                                         */
/* Usage (CMD.EXE):  clamdtest.cmd file [host] [port]                      */
/*        default host 127.0.0.1, port 3310                                */
/*                                                                         */
/* clamd.conf needs:  TCPSocket 3310                                       */
/*                    TCPAddr 127.0.0.1                                    */
/*                                                                         */
/* Sends PING, VERSION, VERSIONCOMMANDS, INSTREAM (the file contents),     */
/* SCAN (the file name) and the old STREAM command. STREAM, SESSION and    */
/* RAWSCAN no longer exist in ClamAV 1.x (reply: UNKNOWN COMMAND); use     */
/* INSTREAM instead. The InStream routine below shows how.                 */
/*                                                                         */
/* INSTREAM protocol: send "zINSTREAM" + '00'x, then chunks of             */
/*   <length: 4 bytes, network byte order><data>, and a chunk with length 0 */
/*   to end. Reply: "stream: OK" or "stream: <name> FOUND" + '00'x.        */
'@echo off'
call RxFuncAdd 'SockLoadFuncs', 'RxSock', 'SockLoadFuncs'
call SockLoadFuncs 'quiet'

parse arg file host port .
if file = '' then do
    say 'usage: clamdtest file [host] [port]'
    exit 2
end
if host = '' then host = '127.0.0.1'
if port = '' then port = 3310
if stream(file, 'c', 'query exists') = '' then do
    say 'file not found: 'file
    exit 2
end
file = stream(file, 'c', 'query exists')   /* full path */

say 'clamd at 'host':'port', file 'file
say ''
call Command 'zPING'
call Command 'zVERSION'
call Command 'zVERSIONCOMMANDS'
call InStream file
call Command 'zSCAN 'file
say '(STREAM was removed in ClamAV 1.x; the answer UNKNOWN COMMAND is'
say ' expected and correct - programs must use INSTREAM, as above:)'
call Command 'zSTREAM'
exit 0

/* send one z-command, print the reply (up to the terminating NUL) */
Command: procedure expose host port
    parse arg cmd
    s = Connect()
    if s < 0 then return
    call SockSend s, cmd || '00'x
    say '> 'cmd
    say '< 'Reply(s)
    call SockSoClose s
    return

/* scan a file with INSTREAM, in chunks of 64 KB */
InStream: procedure expose host port
    parse arg file
    s = Connect()
    if s < 0 then return
    call SockSend s, 'zINSTREAM' || '00'x
    say '> zINSTREAM ('chars(file)' bytes of 'file')'
    call stream file, 'c', 'open read'
    do while chars(file) > 0
        chunk = charin(file, , 65536)
        call SockSend s, d2c(length(chunk), 4) || chunk
    end
    call stream file, 'c', 'close'
    call SockSend s, d2c(0, 4)          /* end of stream */
    say '< 'Reply(s)
    call SockSoClose s
    return

/* connect to clamd; returns the socket or -1 */
Connect: procedure expose host port
    s = SockSocket('AF_INET', 'SOCK_STREAM', 0)
    if s < 0 then do
        say 'SockSocket failed (errno 'errno')'
        return -1
    end
    addr.family = 'AF_INET'
    addr.port   = port
    if verify(host, '0123456789.') = 0 then addr.addr = host
    else do
        if \SockGetHostByName(host, 'h.!') then do
            say 'host not found: 'host
            return -1
        end
        addr.addr = h.!addr
    end
    if SockConnect(s, 'addr.') < 0 then do
        say 'cannot connect to 'host':'port' (errno 'errno') - is clamd running with TCPSocket 'port'?'
        call SockSoClose s
        return -1
    end
    return s

/* read the reply until NUL or until clamd closes the connection */
Reply: procedure
    parse arg s
    answer = ''
    do forever
        n = SockRecv(s, 'buf', 4096)
        if n <= 0 then leave
        answer = answer || buf
        if pos('00'x, answer) > 0 then leave
    end
    answer = translate(strip(answer, 'T', '00'x), ' ', '00'x)
    if answer = '' then answer = '(no reply, connection closed)'
    return answer
