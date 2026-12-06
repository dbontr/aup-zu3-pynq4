// Package main replaces the final, unencrypted U-Boot partition of a ZynqMP
// boot image while preserving the manufacturer's earlier boot stages.
package main

import (
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"strings"
)

type partition struct {
	header int
	start  int
	end    int
	words  [16]uint32
}

func fail(format string, args ...any) {
	fmt.Fprintf(os.Stderr, "ERROR: "+format+"\n", args...)
	os.Exit(1)
}

func readImage(path, expectedHash string) []byte {
	data, err := os.ReadFile(path)
	if err != nil { fail("read %s: %v", path, err) }
	sum := sha256.Sum256(data)
	got := hex.EncodeToString(sum[:])
	if len(expectedHash) != 64 || !strings.EqualFold(got, expectedHash) {
		fail("SHA-256 mismatch for %s: got %s", path, got)
	}
	return data
}

func findUBoot(data []byte) partition {
	if len(data) < 0x2000 { fail("boot image is too short") }
	order := binary.LittleEndian
	at := int(order.Uint32(data[0x9c:]))
	if at < 0x800 || at > len(data)-64 || at%64 != 0 {
		fail("invalid partition header table offset: %#x", at)
	}
	var target partition
	found := false
	seen := make(map[int]bool)
	for i := 0; i < 64; i++ {
		if seen[at] || at < 0 || at > len(data)-64 { fail("invalid partition chain") }
		seen[at] = true
		var p partition
		p.header = at
		var sum uint32
		for j := 0; j < 16; j++ {
			p.words[j] = order.Uint32(data[at+4*j:])
			sum += p.words[j]
		}
		if sum != ^uint32(0) { fail("invalid partition header checksum at %#x", at) }
		start := uint64(p.words[8]) * 4
		length := uint64(p.words[2]) * 4
		if length == 0 || start+length > uint64(len(data)) {
			fail("partition extends beyond boot image")
		}
		p.start, p.end = int(start), int(start+length)
		if p.words[4] == 0x08000000 && p.words[6] == 0x08000000 && p.words[9] == 0x114 {
			if found { fail("multiple matching U-Boot partitions") }
			target, found = p, true
		}
		if p.words[3] == 0 { break }
		at = int(uint64(p.words[3]) * 4)
		if i == 63 { fail("partition chain too long") }
	}
	if !found { fail("A53 EL2 U-Boot partition not found") }
	w := target.words
	if target.end != len(data) || w[0] != w[1] || w[1] != w[2] ||
		w[10] != 1 || w[11] != 0 || w[13] != 0 {
		fail("U-Boot must be the final unauthenticated, unencrypted partition")
	}
	return target
}

func main() {
	vendor := flag.String("vendor", "", "manufacturer BOOT.BIN")
	vendorHash := flag.String("vendor-sha256", "", "expected manufacturer SHA-256")
	control := flag.String("control", "", "boot-tested EDF BOOT.BIN")
	controlHash := flag.String("control-sha256", "", "expected EDF SHA-256")
	output := flag.String("output", "", "new hybrid BOOT.BIN")
	flag.Parse()
	if *vendor == "" || *control == "" || *output == "" || flag.NArg() != 0 {
		fail("specify -vendor -vendor-sha256 -control -control-sha256 -output")
	}
	for _, path := range []string{*vendor, *control} {
		if info, err := os.Lstat(path); err != nil || !info.Mode().IsRegular() {
			fail("input must be an existing regular file: %s", path)
		}
	}
	absOutput, err := filepath.Abs(*output)
	if err != nil { fail("output path: %v", err) }
	for _, path := range []string{*vendor, *control} {
		absInput, err := filepath.Abs(path)
		if err != nil { fail("input path: %v", err) }
		if absOutput == absInput { fail("output must differ from inputs") }
	}

	v := readImage(*vendor, *vendorHash)
	c := readImage(*control, *controlHash)
	vp, cp := findUBoot(v), findUBoot(c)
	payload := c[cp.start:cp.end]
	if len(payload)%4 != 0 { fail("control payload is not word-aligned") }
	if len(payload) > 16*1024*1024 { fail("control payload exceeds size limit") }

	// The vendor U-Boot section is last. Its relocation leaves all earlier
	// partitions and their boot-header metadata at precisely the same bytes.
	result := make([]byte, vp.start+len(payload))
	copy(result, v[:vp.start])
	copy(result[vp.start:], payload)
	w := vp.words
	for _, field := range []int{0, 1, 2} {
		w[field] = uint32(len(payload) / 4)
		binary.LittleEndian.PutUint32(result[vp.header+field*4:], w[field])
	}
	var sum uint32
	for i := 0; i < 15; i++ { sum += w[i] }
	binary.LittleEndian.PutUint32(result[vp.header+60:], ^sum)

	check := findUBoot(result)
	if check.start != vp.start || check.end != len(result) ||
		string(result[check.start:]) != string(payload) {
		fail("constructed partition verification failed")
	}
	if *output == "" { fail("missing output") }
	f, err := os.OpenFile(*output, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0644)
	if err != nil { fail("create output: %v", err) }
	ok := false
	defer func() { f.Close(); if !ok { os.Remove(*output) } }()
	if _, err = f.Write(result); err != nil { fail("write output: %v", err) }
	if err = f.Sync(); err != nil { fail("flush output: %v", err) }
	if err = f.Close(); err != nil { fail("close output: %v", err) }
	ok = true
	hash := sha256.Sum256(result)
	fmt.Printf("HYBRID_BOOT_SHA256=%x\nVENDOR_PREFIX_BYTES=%d\nUBOOT_BYTES=%d\nHYBRID_BOOT_BYTES=%d\n", hash, vp.start, len(payload), len(result))
}
