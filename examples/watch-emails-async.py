#!/bin/python

import asyncio
import codecs
import email
import email.policy
import queue
import random
import select
import sys
import threading
import traceback

from email.message import EmailMessage
from collections.abc import Generator


def read_line_iter(
    delim:str="\0",
    timeout:float=0.1,
    encoding:str="utf-8"
) -> Generator[str]:
    assert timeout > 0

    decoder = codecs.getincrementaldecoder(encoding=encoding)()

    stop_reading = False
    remaining_str = ""

    fd_tgt = sys.stdin.fileno()
    poller = select.epoll()
    poller.register(fd_tgt, select.POLLIN|select.POLLHUP)

    while not stop_reading:
        io_event_list = poller.poll(timeout)

        for io_event in io_event_list:
            fd, event = io_event
            assert fd_tgt == fd

            if event == select.POLLHUP:
                print("ERROR: stdin closed")
                stop_reading = True
            elif event == select.POLLIN:
                bdata = sys.stdin.buffer.read1() # ty: ignore[unresolved-attribute]

                text = decoder.decode(bdata)
                remaining_str += text
                chunk_list = remaining_str.split(delim)

                if len(chunk_list) > 0:
                    remaining_str = chunk_list.pop()

                yield from chunk_list

            else:
                print("ERROR: unexpected condition")
                stop_reading = True

    poller.unregister(fd_tgt)
    poller.close()


async def handle_email(email_msg: EmailMessage):
    subject = email_msg.get("Subject")
    from_addr = email_msg.get("From")
    # print(f"{subject} ({from_addr})")

    rand_delay = random.randint(10, 60)
    proc = await asyncio.subprocess.create_subprocess_shell(
        f"sleep {rand_delay}; echo \"[$BASHPID] {subject} ({from_addr})\"",
        stdout=sys.stdout
    )
    print(f"PID {proc.pid} started")

    async def wait_for_proc(proc: asyncio.subprocess.Process) -> int:
        return_code = await proc.wait()
        return return_code

    def cb_proc_completion(task: asyncio.Task[int]):
        status = "success" if task.result() == 0 else "failed"
        print(f"PID {proc.pid} finished ({status})")

    task = asyncio.create_task(wait_for_proc(proc))
    task.add_done_callback(cb_proc_completion)


async def consume_email(
    email_queue: queue.Queue[EmailMessage],
    stop_flg: threading.Event
):
    while not stop_flg.is_set():
        try:
            email_msg = email_queue.get_nowait()
            await asyncio.create_task(handle_email(email_msg))
        except queue.Empty:
            await asyncio.sleep(0.1)
            continue
        # except queue.ShutDown:
        #     break


def main() -> int:
    exit_status = 0

    email_queue: queue.Queue[EmailMessage] = queue.Queue()
    stop_flg = threading.Event()
    stop_flg.clear()

    consumer_thread = threading.Thread(
        target=lambda: asyncio.run(consume_email(email_queue, stop_flg))
    )
    consumer_thread.start()

    try:
        for raw_email_body in read_line_iter("\0"):
            email_msg = email.message_from_string(
                raw_email_body,
                policy=email.policy.EmailPolicy(utf8=True)
            )
            email_queue.put(email_msg)
    except KeyboardInterrupt:
        pass
    except Exception as e:
        print(f"Error: {e}\n{traceback.format_exc()}")
        exit_status = 1
    finally:
        stop_flg.set()
        consumer_thread.join()

    return exit_status


if __name__ == "__main__":
    exit_status = main()
    sys.exit(exit_status)
