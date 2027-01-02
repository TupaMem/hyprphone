//! wl_shm buffers for the keyboard, the rescue picker and echo.rs, with simple reuse:
//! a buffer the compositor still reads from is never drawn into.
use std::os::fd::{AsFd, FromRawFd, OwnedFd};

use wayland_client::protocol::{wl_buffer, wl_shm, wl_shm_pool};
use wayland_client::{Dispatch, QueueHandle};

pub struct Buf {
    pub id: u32,
    pub buffer: wl_buffer::WlBuffer,
    pool: wl_shm_pool::WlShmPool,
    _fd: OwnedFd,
    map: *mut u8,
    len: usize,
    pub w: u32,
    pub h: u32,
    pub busy: bool,
}

impl Buf {
    pub fn data(&mut self) -> &mut [u8] {
        // SAFETY: map is a live MAP_SHARED mapping of len bytes owned by this Buf
        unsafe { std::slice::from_raw_parts_mut(self.map, self.len) }
    }

    /// `size`: width, height, bytes in a row.
    pub fn new<D>(shm: &wl_shm::WlShm, qh: &QueueHandle<D>, size: (u32, u32, u32), format: wl_shm::Format, id: u32) -> Option<Buf>
    where
        D: Dispatch<wl_shm_pool::WlShmPool, ()> + Dispatch<wl_buffer::WlBuffer, u32> + 'static,
    {
        let (w, h, stride) = size;
        let len = (stride * h) as usize;
        // SAFETY: plain libc calls; the fd is checked and owned right away
        let fd = unsafe {
            let raw = libc::memfd_create(c"hyprphone-shm".as_ptr(), libc::MFD_CLOEXEC);
            if raw < 0 {
                return None;
            }
            OwnedFd::from_raw_fd(raw)
        };
        use std::os::fd::AsRawFd;
        // SAFETY: fd is a fresh memfd
        let map = unsafe {
            if libc::ftruncate(fd.as_raw_fd(), len as libc::off_t) != 0 {
                return None;
            }
            let p = libc::mmap(std::ptr::null_mut(), len, libc::PROT_READ | libc::PROT_WRITE, libc::MAP_SHARED, fd.as_raw_fd(), 0);
            if p == libc::MAP_FAILED {
                return None;
            }
            p as *mut u8
        };
        let pool = shm.create_pool(fd.as_fd(), len as i32, qh, ());
        let buffer = pool.create_buffer(0, w as i32, h as i32, stride as i32, format, qh, id);
        Some(Buf { id, buffer, pool, _fd: fd, map, len, w, h, busy: false })
    }
}

impl Drop for Buf {
    fn drop(&mut self) {
        self.buffer.destroy();
        self.pool.destroy();
        // SAFETY: unmapping the mapping created in Shm::alloc
        unsafe {
            libc::munmap(self.map as *mut libc::c_void, self.len);
        }
    }
}

#[derive(Default)]
pub struct Shm {
    bufs: Vec<Buf>,
    next_id: u32,
}

impl Shm {
    /// A free buffer of w x h pixels, allocating one when needed. Buffers of another size are dropped.
    pub fn get<D>(&mut self, shm: &wl_shm::WlShm, qh: &QueueHandle<D>, w: u32, h: u32) -> Option<&mut Buf>
    where
        D: Dispatch<wl_shm_pool::WlShmPool, ()> + Dispatch<wl_buffer::WlBuffer, u32> + 'static,
    {
        self.bufs.retain(|b| b.busy || (b.w == w && b.h == h));
        if let Some(i) = self.bufs.iter().position(|b| !b.busy && b.w == w && b.h == h) {
            return self.bufs.get_mut(i);
        }
        if self.bufs.len() >= 3 {
            return None; // all busy; draw again on release
        }
        self.next_id += 1;
        let buf = Buf::new(shm, qh, (w, h, w * 4), wl_shm::Format::Argb8888, self.next_id)?;
        self.bufs.push(buf);
        self.bufs.last_mut()
    }

    pub fn release(&mut self, id: u32) {
        if let Some(b) = self.bufs.iter_mut().find(|b| b.id == id) {
            b.busy = false;
        }
    }

    pub fn clear(&mut self) {
        self.bufs.clear();
    }
}

/// Monotonic milliseconds, for wl and virtual-keyboard timestamps.
pub fn now_ms() -> u32 {
    let mut ts = libc::timespec { tv_sec: 0, tv_nsec: 0 };
    // SAFETY: valid pointer to a timespec
    unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut ts) };
    (ts.tv_sec as u64 * 1000 + ts.tv_nsec as u64 / 1_000_000) as u32
}
