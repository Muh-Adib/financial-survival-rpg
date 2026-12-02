import React, { useState } from 'react';
import { Button, Platform, ScrollView, Text, View } from 'react-native';
import * as SQLite from 'expo-sqlite';
import * as ImagePicker from 'expo-image-picker';
import * as Auth from 'expo-local-authentication';
import * as SecureStore from 'expo-secure-store';
import * as Notifications from 'expo-notifications';
import { schema, validatePair } from './ledger';

async function databaseProbe(): Promise<string> {
  const name = 'synthetic-probe-' + Date.now() + '.db';
  const db = await SQLite.openDatabaseAsync(name);
  try {
    await db.execAsync(schema);
    const insert = 'INSERT INTO probe_journal VALUES (?,?,?,?)';
    await db.runAsync(insert, 'u', 'one', validatePair(100, 100), 100);
    await db.runAsync(insert, 'v', 'one', 200, 200);
    let rejected = false;
    let inserted = false;
    try {
      await db.withExclusiveTransactionAsync(async tx => {
        const result = await tx.runAsync(insert, 'u', 'two', 100, 100);
        if (result.changes !== 1) throw new Error('Initial write did not occur');
        inserted = true;
        try {
          await tx.runAsync(insert, 'u', 'bad', 100, 99);
        } catch (error) {
          // Only count the deliberately invalid statement as the expected failure.
          if (!/constraint/i.test(String(error))) throw error;
          rejected = true;
          throw error;
        }
      });
    } catch (error) {
      if (!inserted || !rejected) throw error;
    }
    const row = await db.getFirstAsync<{ n: number }>('SELECT COUNT(*) AS n FROM probe_journal WHERE scope=?', 'u');
    const other = await db.getFirstAsync<{ n: number }>('SELECT COUNT(*) AS n FROM probe_journal WHERE scope=?', 'v');
    if (!inserted || !rejected || row?.n !== 1 || other?.n !== 1) throw new Error('Rollback probe failed');
    return 'Synthetic SQLite rollback passed; encryption not tested.';
  } finally {
    await db.closeAsync();
    await SQLite.deleteDatabaseAsync(name);
  }
}

export default function App() {
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState('No tests run.');
  async function run(probe: () => Promise<string>) {
    if (busy) return;
    setBusy(true);
    setResult('Running...');
    try { setResult(await probe()); }
    catch { setResult('Probe failed. Inspect synthetic diagnostic locally.'); }
    finally { setBusy(false); }
  }
  return (
    <ScrollView contentContainerStyle={{padding: 32, paddingTop: 64, gap: 16}}>
      <Text accessibilityRole="header" style={{fontSize: 24, fontWeight: 'bold'}}>Native capability spike</Text>
      <Text>Synthetic data only. No financial accounts or notification capture.</Text>
      <Button disabled={busy} title="SQLite rollback" onPress={() => void run(databaseProbe)} />
      <Button disabled={busy} title="Camera permission" onPress={() => void run(async () => {
        const p = await ImagePicker.requestCameraPermissionsAsync();
        return p.granted ? 'Camera permission granted; capture not tested.' : 'Camera permission not granted.';
      })} />
      <Button disabled={busy} title="Biometric availability" onPress={() => void run(async () => {
        if (!await Auth.hasHardwareAsync() || !await Auth.isEnrolledAsync()) return 'Biometrics unavailable or not enrolled.';
        const r = await Auth.authenticateAsync({promptMessage: 'Synthetic local authentication test',disableDeviceFallback:true});
        return r.success ? 'Local authentication succeeded.' : 'Authentication cancelled or failed.';
      })} />
      <Button disabled={busy} title="SecureStore round trip" onPress={() => void run(async () => {
        const key = 'fsr-spike-marker';
        try {
          await SecureStore.setItemAsync(key, 'synthetic');
          if (await SecureStore.getItemAsync(key) !== 'synthetic') throw new Error('Mismatch');
          return 'Synthetic marker round trip passed.';
        } finally { await SecureStore.deleteItemAsync(key); }
      })} />
      <Button disabled={busy} title="Reminder permission" onPress={() => void run(async () => {
        if (Platform.OS === 'android') await Notifications.setNotificationChannelAsync('spike', {name:'Synthetic reminders',importance:Notifications.AndroidImportance.DEFAULT});
        const p = await Notifications.requestPermissionsAsync();
        return p.granted ? 'Own notification permission granted; delivery not tested.' : 'Reminder permission not granted.';
      })} />
      <View accessibilityLiveRegion="polite"><Text>{result}</Text></View>
      <Text>OCR, notification listener, Shortcuts and encryption/recovery: pending device validation.</Text>
    </ScrollView>
  );
}
