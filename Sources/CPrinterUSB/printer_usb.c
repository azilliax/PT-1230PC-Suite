/*
 * printer_usb.c
 * PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
 *
 * Minimal USB access for the PT-1230PC label printer using IOKit's IOUSBInterfaceInterface,
 * the same user-space API that CUPS's USB backend and libusb use on macOS.
 *
 * How it works:
 *   1. Find the printer (IOUSBHostDevice, matched on idVendor / idProduct), then
 *      walk its children in the IORegistry to find its IOUSBHostInterface (interface 0).
 *      Interfaces can't be matched directly on vendor/product + interface number:
 *      IOKit's USB matching rules ignore that combination.
 *   2. Create a CFPlugIn for it and get an IOUSBInterfaceInterface300.
 *   3. Open the interface (exclusive access) and find its bulk IN and OUT pipes.
 *   4. Read and write with ReadPipeTO / WritePipeTO, which take timeouts.
 *
 * No entitlement or kernel extension is needed: the app isn't sandboxed, and macOS
 * has no kernel driver that claims this printer's interface.
 *
 * Apple documentation: "USB Device Interface Guide" and the IOUSBLib.h header
 * (IOKit.framework).
 */

#include "printer_usb.h"

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/usb/IOUSBLib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* An opened printer interface. Pipe numbers are IOKit pipe references (1-based), not endpoint addresses. */
struct PTUSBDevice {
    IOUSBInterfaceInterface300 **intf;
    UInt8 pipe_out;   /* bulk OUT: commands and raster data to the printer */
    UInt8 pipe_in;    /* bulk IN: status replies from the printer */
};

/* Stores an integer in an IOKit matching dictionary. */
static void set_num(CFMutableDictionaryRef dict, CFStringRef key, int32_t value) {
    CFNumberRef n = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &value);
    CFDictionarySetValue(dict, key, n);
    CFRelease(n);
}

/* Finds the first USB *device* (IOUSBHostDevice) with this vendor/product ID.
 *
 * Note: this only works for devices. USB matching in IOKit follows the USB Common
 * Class Specification rules, and for *interfaces* `idVendor + idProduct +
 * bInterfaceNumber` is not a valid combination (it also needs bConfigurationValue),
 * so such a dictionary silently matches nothing. Interfaces are found by walking the
 * device's children instead; see find_interface(). */
static io_service_t match_device(uint16_t vid, uint16_t pid) {
    CFMutableDictionaryRef m = IOServiceMatching("IOUSBHostDevice");
    if (!m) return IO_OBJECT_NULL;
    set_num(m, CFSTR("idVendor"), vid);
    set_num(m, CFSTR("idProduct"), pid);
    // IOServiceGetMatchingService consumes the dictionary reference.
    return IOServiceGetMatchingService(MACH_PORT_NULL, m);
}

/* Reads an integer property of a registry entry, or returns -1. */
static int int_property(io_registry_entry_t entry, CFStringRef key) {
    int value = -1;
    CFTypeRef p = IORegistryEntryCreateCFProperty(entry, key, kCFAllocatorDefault, 0);
    if (p) {
        if (CFGetTypeID(p) == CFNumberGetTypeID()) CFNumberGetValue((CFNumberRef)p, kCFNumberIntType, &value);
        CFRelease(p);
    }
    return value;
}

/* Finds the printer's USB interface by walking the device's children in the
 * IORegistry. Prefers interface 0; otherwise takes the lowest-numbered interface.
 * `*count` receives the number of interfaces seen (for error messages).
 * Returns a retained service the caller must release, or IO_OBJECT_NULL. */
static io_service_t find_interface(uint16_t vid, uint16_t pid, int *count) {
    if (count) *count = 0;
    io_service_t dev = match_device(vid, pid);
    if (dev == IO_OBJECT_NULL) return IO_OBJECT_NULL;

    io_service_t best = IO_OBJECT_NULL;
    int best_num = 1 << 30;
    io_iterator_t it = IO_OBJECT_NULL;
    if (IORegistryEntryCreateIterator(dev, kIOServicePlane, kIORegistryIterateRecursively, &it) == KERN_SUCCESS) {
        io_object_t child;
        while ((child = IOIteratorNext(it)) != IO_OBJECT_NULL) {
            if (IOObjectConformsTo(child, "IOUSBHostInterface")) {
                if (count) (*count)++;
                int num = int_property(child, CFSTR("bInterfaceNumber"));
                if (num >= 0 && num < best_num) {
                    if (best != IO_OBJECT_NULL) IOObjectRelease(best);
                    best = child;           // keep this reference
                    best_num = num;
                    continue;
                }
            }
            IOObjectRelease(child);
        }
        IOObjectRelease(it);
    }
    IOObjectRelease(dev);
    return best;
}

/* See header. Only looks in the IORegistry; doesn't open the device. */
int pt_present(uint16_t vid, uint16_t pid) {
    io_service_t s = match_device(vid, pid);
    if (s == IO_OBJECT_NULL) return 0;
    IOObjectRelease(s);
    return 1;
}

/// If macOS left the device unconfigured (no interface nubs), select configuration 1.
static void configure_device(uint16_t vid, uint16_t pid) {
    io_service_t s = match_device(vid, pid);
    if (s == IO_OBJECT_NULL) return;

    IOCFPlugInInterface **plug = NULL;
    SInt32 score = 0;
    kern_return_t kr = IOCreatePlugInInterfaceForService(
        s, kIOUSBDeviceUserClientTypeID, kIOCFPlugInInterfaceID, &plug, &score);
    IOObjectRelease(s);
    if (kr != KERN_SUCCESS || !plug) return;

    IOUSBDeviceInterface **dev = NULL;
    (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID), (LPVOID *)&dev);
    IODestroyPlugInInterface(plug);
    if (!dev) return;

    if ((*dev)->USBDeviceOpen(dev) == kIOReturnSuccess) {
        IOUSBConfigurationDescriptorPtr cfg = NULL;
        if ((*dev)->GetConfigurationDescriptorPtr(dev, 0, &cfg) == kIOReturnSuccess && cfg) {
            (*dev)->SetConfiguration(dev, cfg->bConfigurationValue);
        }
        (*dev)->USBDeviceClose(dev);
    }
    (*dev)->Release(dev);
}

/* See header. Steps 1–3 from the comment at the top of this file. */
PTUSBDevice *pt_open(uint16_t vid, uint16_t pid, char *err, size_t err_len) {
    if (err && err_len) err[0] = 0;

    int n_interfaces = 0;
    io_service_t s = find_interface(vid, pid, &n_interfaces);
    if (s == IO_OBJECT_NULL) {
        // No interface nubs usually means macOS hasn't selected a configuration yet.
        configure_device(vid, pid);
        usleep(400000);
        s = find_interface(vid, pid, &n_interfaces);
    }
    if (s == IO_OBJECT_NULL) {
        snprintf(err, err_len,
                 "The printer is attached but its USB interface isn't available "
                 "(%d interface%s found). Unplug the printer, turn it off and on, and plug it in again.",
                 n_interfaces, n_interfaces == 1 ? "" : "s");
        return NULL;
    }

    IOCFPlugInInterface **plug = NULL;
    SInt32 score = 0;
    kern_return_t kr = IOCreatePlugInInterfaceForService(
        s, kIOUSBInterfaceUserClientTypeID, kIOCFPlugInInterfaceID, &plug, &score);
    IOObjectRelease(s);
    if (kr != KERN_SUCCESS || !plug) {
        snprintf(err, err_len, "Couldn't create a USB plug-in for the printer (0x%08x).", kr);
        return NULL;
    }

    IOUSBInterfaceInterface300 **intf = NULL;
    (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(kIOUSBInterfaceInterfaceID300), (LPVOID *)&intf);
    IODestroyPlugInInterface(plug);
    if (!intf) {
        snprintf(err, err_len, "Couldn't get the printer's USB interface.");
        return NULL;
    }

    IOReturn r = (*intf)->USBInterfaceOpen(intf);
    if (r != kIOReturnSuccess) {
        if (r == kIOReturnExclusiveAccess) {
            snprintf(err, err_len, "Another app or driver is using the printer. Quit other label software and try again.");
        } else {
            snprintf(err, err_len, "Couldn't open the printer (0x%08x).", r);
        }
        (*intf)->Release(intf);
        return NULL;
    }

    UInt8 n_ep = 0, pipe_out = 0, pipe_in = 0;
    (*intf)->GetNumEndpoints(intf, &n_ep);
    for (UInt8 i = 1; i <= n_ep; i++) {
        UInt8 dir = 0, num = 0, type = 0, interval = 0;
        UInt16 mps = 0;
        if ((*intf)->GetPipeProperties(intf, i, &dir, &num, &type, &mps, &interval) != kIOReturnSuccess) continue;
        if (type != kUSBBulk) continue;
        if (dir == kUSBOut && !pipe_out) pipe_out = i;
        if (dir == kUSBIn && !pipe_in) pipe_in = i;
    }
    if (!pipe_out || !pipe_in) {
        snprintf(err, err_len, "The printer's USB endpoints weren't found.");
        (*intf)->USBInterfaceClose(intf);
        (*intf)->Release(intf);
        return NULL;
    }

    PTUSBDevice *dev = calloc(1, sizeof(PTUSBDevice));
    dev->intf = intf;
    dev->pipe_out = pipe_out;
    dev->pipe_in = pipe_in;
    return dev;
}

/* See header. On timeout or stall, both ends of the pipe are reset so the next write can work. */
int32_t pt_write(PTUSBDevice *dev, const uint8_t *data, uint32_t len, uint32_t timeout_ms) {
    if (!dev || !data) return kIOReturnBadArgument;
    IOReturn r = (*dev->intf)->WritePipeTO(dev->intf, dev->pipe_out, (void *)data, len, timeout_ms, timeout_ms);
    if (r == kIOUSBTransactionTimeout || r == kIOUSBPipeStalled) {
        (*dev->intf)->ClearPipeStallBothEnds(dev->intf, dev->pipe_out);
    }
    return r;
}

/* See header. A timeout is normal when polling for status, so it is reported as success with 0 bytes. */
int32_t pt_read(PTUSBDevice *dev, uint8_t *buf, uint32_t *len, uint32_t timeout_ms) {
    if (!dev || !buf || !len) return kIOReturnBadArgument;
    UInt32 size = *len;
    IOReturn r = (*dev->intf)->ReadPipeTO(dev->intf, dev->pipe_in, buf, &size, timeout_ms, timeout_ms);
    if (r == kIOUSBTransactionTimeout) {
        // Nothing to read is normal while polling; reset the host side of the pipe.
        (*dev->intf)->ClearPipeStall(dev->intf, dev->pipe_in);
        *len = 0;
        return kIOReturnSuccess;
    }
    if (r == kIOUSBPipeStalled) {
        (*dev->intf)->ClearPipeStallBothEnds(dev->intf, dev->pipe_in);
    }
    *len = (r == kIOReturnSuccess) ? size : 0;
    return r;
}

/* See header. Safe to call with NULL. */
void pt_close(PTUSBDevice *dev) {
    if (!dev) return;
    if (dev->intf) {
        (*dev->intf)->USBInterfaceClose(dev->intf);
        (*dev->intf)->Release(dev->intf);
    }
    free(dev);
}
