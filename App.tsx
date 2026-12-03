import AsyncStorage from '@react-native-async-storage/async-storage';
import { Ionicons } from '@expo/vector-icons';
import * as Contacts from 'expo-contacts/legacy';
import { StatusBar } from 'expo-status-bar';
import { useEffect, useRef, useState } from 'react';
import {
  FlatList, Linking, Platform, Pressable, ScrollView, StyleSheet, Text,
  TextInput, View,
} from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';

const colors = {
  background: '#121510', panel: '#20251c', border: '#343c2f',
  text: '#f1f4e9', muted: '#aab3a0', accent: '#d8efab', ink: '#242e18',
};
const historyKey = 'vani.recents.v1';
const keys = [
  ['1', ''], ['2', 'ABC'], ['3', 'DEF'],
  ['4', 'GHI'], ['5', 'JKL'], ['6', 'MNO'],
  ['7', 'PQRS'], ['8', 'TUV'], ['9', 'WXYZ'],
  ['*', ''], ['0', '+'], ['#', ''],
];
const tabs = [
  { label: 'Keypad', icon: 'keypad-outline' },
  { label: 'Recents', icon: 'time-outline' },
  { label: 'Contacts', icon: 'people-outline' },
] as const;
type Tab = typeof tabs[number]['label'];
type Entry = { id: string; name?: string; number: string; date?: number };
type ContactStatus = 'idle' | 'loading' | 'granted' | 'denied' | 'blocked' | 'error';
type Icon = keyof typeof Ionicons.glyphMap;

function normalizeNumber(value: string) {
  return value.replace(/[\s().-]/g, '');
}

function Dialer() {
  const [tab, setTab] = useState<Tab>('Keypad');
  const [number, setNumber] = useState('');
  const [notice, setNotice] = useState('');
  const [history, setHistory] = useState<Entry[]>([]);
  const [historyReady, setHistoryReady] = useState(false);
  const [contacts, setContacts] = useState<Entry[]>([]);
  const [contactStatus, setContactStatus] = useState<ContactStatus>('idle');
  const [query, setQuery] = useState('');
  const [calling, setCalling] = useState(false);
  const longPressed = useRef(false);

  useEffect(() => {
    let active = true;
    AsyncStorage.getItem(historyKey).then((saved) => {
      if (active && saved) setHistory(JSON.parse(saved));
    }).catch(() => {
      if (active) setNotice('Recent calls could not be loaded.');
    }).finally(() => {
      if (active) setHistoryReady(true);
    });
    return () => { active = false; };
  }, []);

  async function call() {
    const dialed = normalizeNumber(number);
    if (!/^\+?[0-9*#]*[0-9][0-9*#]*$/.test(dialed)) {
      setNotice('Enter a valid phone number.');
      return;
    }
    setNotice('');
    setCalling(true);
    try {
      const uri = 'tel:' + dialed.replace(/#/g, '%23');
      if (Platform.OS === 'web') {
        // Keep the keypad open if the browser has no telephone handler.
        window.open(uri, '_blank', 'noopener');
      } else {
        await Linking.openURL(uri);
      }
      const date = Date.now();
      const name = contacts.find((contact) => normalizeNumber(contact.number) === dialed)?.name;
      const next = [{ id: String(date), name, number: dialed, date }, ...history].slice(0, 50);
      setHistory(next);
      try {
        await AsyncStorage.setItem(historyKey, JSON.stringify(next));
      } catch {
        setNotice('This number could not be saved to recents.');
      }
    } catch {
      setNotice('Could not open calling on this device.');
    } finally {
      setCalling(false);
    }
  }

  async function loadContacts(ask: boolean) {
    setContactStatus('loading');
    try {
      const permission = await (ask
        ? Contacts.requestPermissionsAsync()
        : Contacts.getPermissionsAsync());
      if (!permission.granted) {
        setContactStatus(permission.canAskAgain ? 'denied' : 'blocked');
        return;
      }
      const { data } = await Contacts.getContactsAsync({
        fields: [Contacts.Fields.PhoneNumbers],
        sort: Contacts.SortTypes.FirstName,
      });
      setContacts(data.flatMap((contact) =>
        (contact.phoneNumbers ?? []).flatMap((phone, index) => phone.number
          ? [{ id: contact.id + '-' + index, name: contact.name, number: phone.number }]
          : [])));
      setContactStatus('granted');
    } catch {
      setContactStatus('error');
    }
  }

  function selectTab(next: Tab) {
    setTab(next);
    setNotice('');
    if (next === 'Contacts' && Platform.OS !== 'web' && contactStatus !== 'loading') {
      void loadContacts(false);
    }
  }

  function selectNumber(next: string) {
    setNumber(next);
    selectTab('Keypad');
  }

  function addDigit(digit: string) {
    setNotice('');
    setNumber((current) => (current + digit).slice(0, 40));
  }

  const search = query.trim().toLowerCase();
  const results = contacts.filter((contact) =>
    contact.name?.toLowerCase().includes(search) || contact.number.includes(search));

  function renderEntry({ item }: { item: Entry }) {
    return (
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={item.name ? 'Dial ' + item.name + ', ' + item.number : 'Dial ' + item.number}
        onPress={() => selectNumber(item.number)}
        style={({ pressed }) => [styles.entry, pressed && styles.pressed]}
      >
        <View style={styles.entryIcon}>
          <Ionicons name={tab === 'Recents' ? 'arrow-up-outline' : 'person-outline'} size={20} color={colors.accent} />
        </View>
        <View style={styles.entryText}>
          <Text style={styles.entryTitle} numberOfLines={1}>{item.name || item.number}</Text>
          {item.name && <Text style={styles.muted}>{item.number}</Text>}
          {item.date && <Text style={styles.muted}>{new Date(item.date).toLocaleString()}</Text>}
        </View>
        <Ionicons name="chevron-forward" size={18} color={colors.muted} />
      </Pressable>
    );
  }

  function empty(icon: Icon, title: string, description: string) {
    return (
      <View style={styles.empty}>
        <View style={styles.entryIcon}><Ionicons name={icon} color={colors.accent} size={24} /></View>
        <Text style={styles.entryTitle}>{title}</Text>
        <Text style={[styles.muted, styles.centered]}>{description}</Text>
      </View>
    );
  }

  return (
    <SafeAreaView style={styles.screen}>
      <StatusBar style="light" />
      <View style={styles.shell}>
        <View style={styles.header}>
          <View style={styles.brandIcon}><Ionicons name="call" color={colors.ink} size={19} /></View>
          <Text accessibilityRole="header" style={styles.brand}>Vani</Text>
        </View>

        {tab === 'Keypad' && (
          <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={styles.padArea} showsVerticalScrollIndicator={false}>
            <TextInput
              accessibilityLabel="Phone number"
              placeholder="Enter a number"
              placeholderTextColor={colors.muted}
              keyboardType="phone-pad"
              showSoftInputOnFocus={false}
              value={number}
              maxLength={40}
              onChangeText={(value) => {
                setNotice('');
                setNumber(value.replace(/[^0-9+*#().\s-]/g, ''));
              }}
              style={styles.number}
            />
            {notice !== '' && <Text accessibilityLiveRegion="polite" style={[styles.muted, styles.centered]}>{notice}</Text>}
            <View style={styles.grid}>
              {keys.map(([digit, letters]) => (
                <Pressable
                  key={digit}
                  accessibilityRole="button"
                  accessibilityLabel={digit}
                  accessibilityHint={digit === '0' ? 'Hold to enter plus' : undefined}
                  onPressIn={() => { longPressed.current = false; }}
                  onPress={() => { if (!longPressed.current) addDigit(digit); }}
                  onLongPress={digit === '0' ? () => {
                    longPressed.current = true;
                    addDigit('+');
                  } : undefined}
                  style={({ pressed }) => [styles.key, pressed && styles.pressed]}
                >
                  <Text style={styles.digit}>{digit}</Text>
                  <Text style={styles.letters}>{letters}</Text>
                </Pressable>
              ))}
            </View>
            <View style={styles.actions}>
              <View style={styles.delete} />
              <Pressable
                accessibilityRole="button"
                accessibilityLabel="Call"
                disabled={!number || calling || !historyReady}
                onPress={call}
                style={({ pressed }) => [styles.call, (!number || calling) && styles.disabled, pressed && styles.pressed]}
              >
                <Ionicons name="call" size={22} color={colors.ink} />
                <Text style={styles.callText}>Call</Text>
              </Pressable>
              <Pressable
                accessibilityRole="button"
                accessibilityLabel="Delete digit"
                accessibilityHint="Hold to clear the number"
                disabled={!number}
                onPress={() => {
                  setNotice('');
                  setNumber((current) => current.slice(0, -1));
                }}
                onLongPress={() => { setNumber(''); setNotice(''); }}
                style={[styles.delete, !number && styles.disabled]}
              >
                <Ionicons name="backspace-outline" size={24} color={colors.text} />
              </Pressable>
            </View>
          </ScrollView>
        )}

        {tab === 'Recents' && (
          <View style={styles.page}>
            <Text accessibilityRole="header" style={styles.title}>Recents</Text>
            <FlatList
              data={history}
              renderItem={renderEntry}
              ListEmptyComponent={empty('time-outline', historyReady ? 'No recent numbers' : 'Loading recents…',
                historyReady ? 'Numbers opened for calling in Vani appear here.' : '')}
            />
          </View>
        )}

        {tab === 'Contacts' && (
          <View style={styles.page}>
            <Text accessibilityRole="header" style={styles.title}>Contacts</Text>
            {contactStatus === 'granted' && <>
              <TextInput
                accessibilityLabel="Search contacts"
                placeholder="Search contacts"
                placeholderTextColor={colors.muted}
                value={query}
                onChangeText={setQuery}
                style={styles.search}
              />
              <FlatList
                data={results}
                renderItem={renderEntry}
                keyboardShouldPersistTaps="handled"
                ListEmptyComponent={empty('people-outline', search ? 'No matching contacts' : 'No contacts with numbers', '')}
              />
            </>}
            {Platform.OS === 'web' && empty('people-outline', 'Contacts are available on mobile', 'Open Vani on Android or iOS to access device contacts.')}
            {Platform.OS !== 'web' && contactStatus !== 'granted' && (
              <>
                {empty('people-outline',
                  contactStatus === 'loading' ? 'Loading contacts…' :
                  contactStatus === 'error' ? 'Could not load contacts' : 'Connect your contacts',
                  contactStatus === 'blocked' ? 'Allow contact access in your device settings.' :
                  contactStatus === 'denied' ? 'Allow access to find and dial numbers saved on this device.' : '')}
                {contactStatus !== 'loading' && (
                  <Pressable
                    accessibilityRole="button"
                    style={styles.permission}
                    onPress={() => contactStatus === 'blocked'
                      ? Linking.openSettings().catch(() => setContactStatus('error'))
                      : loadContacts(true)}
                  >
                    <Text style={styles.callText}>{contactStatus === 'blocked' ? 'Open settings' :
                      contactStatus === 'error' ? 'Try again' : 'Allow access'}</Text>
                  </Pressable>
                )}
              </>
            )}
          </View>
        )}

        <View accessibilityRole="tablist" style={styles.nav}>
          {tabs.map(({ label, icon }) => (
            <Pressable
              key={label}
              accessibilityRole="tab"
              accessibilityState={{ selected: label === tab }}
              onPress={() => selectTab(label)}
              style={[styles.tab, label === tab && styles.selectedTab]}
            >
              <Ionicons name={icon} color={label === tab ? colors.accent : colors.muted} size={20} />
              <Text style={[styles.tabText, label === tab && styles.selectedText]}>{label}</Text>
            </Pressable>
          ))}
        </View>
      </View>
    </SafeAreaView>
  );
}

export default function App() {
  return <SafeAreaProvider><Dialer /></SafeAreaProvider>;
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  shell: { flex: 1, width: '100%', maxWidth: 450, alignSelf: 'center', paddingHorizontal: 22 },
  header: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 17, borderBottomWidth: 1, borderColor: colors.border },
  brandIcon: { width: 36, height: 36, borderRadius: 12, backgroundColor: colors.accent, alignItems: 'center', justifyContent: 'center' },
  brand: { color: colors.text, fontSize: 26, fontWeight: '700', letterSpacing: -1 },
  padArea: { flexGrow: 1, justifyContent: 'center', gap: 16, paddingVertical: 16 },
  number: { color: colors.text, fontSize: 30, fontWeight: '500', textAlign: 'center', minHeight: 56, paddingHorizontal: 6 },
  grid: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', rowGap: 9 },
  key: { width: '31.5%', minHeight: 62, justifyContent: 'center', alignItems: 'center', borderRadius: 19, backgroundColor: colors.panel, borderWidth: 1, borderColor: colors.border },
  digit: { color: colors.text, fontSize: 27, lineHeight: 30 },
  letters: { color: colors.muted, fontSize: 9, lineHeight: 13, fontWeight: '700', letterSpacing: 2 },
  actions: { flexDirection: 'row', gap: 12, alignItems: 'center' },
  call: { flex: 1, flexDirection: 'row', gap: 9, alignItems: 'center', justifyContent: 'center', minHeight: 52, borderRadius: 26, backgroundColor: colors.accent },
  callText: { color: colors.ink, fontSize: 15, fontWeight: '700' },
  delete: { width: 48, height: 48, alignItems: 'center', justifyContent: 'center' },
  disabled: { opacity: 0.42 },
  pressed: { opacity: 0.72 },
  nav: { flexDirection: 'row', borderTopWidth: 1, borderColor: colors.border, paddingVertical: 10, gap: 8 },
  tab: { flex: 1, minHeight: 54, justifyContent: 'center', alignItems: 'center', gap: 4, borderRadius: 16 },
  selectedTab: { backgroundColor: colors.panel },
  tabText: { color: colors.muted, fontSize: 12, fontWeight: '600' },
  selectedText: { color: colors.accent },
  page: { flex: 1, paddingTop: 22 },
  title: { color: colors.text, fontSize: 30, fontWeight: '700', marginBottom: 16 },
  entry: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 12, borderBottomWidth: 1, borderColor: colors.border },
  entryIcon: { width: 44, height: 44, borderRadius: 15, backgroundColor: colors.panel, alignItems: 'center', justifyContent: 'center' },
  entryText: { flex: 1, gap: 3 },
  entryTitle: { color: colors.text, fontSize: 16, fontWeight: '600' },
  muted: { color: colors.muted, fontSize: 13 },
  centered: { textAlign: 'center' },
  empty: { gap: 10, paddingVertical: 24, alignItems: 'center' },
  permission: { backgroundColor: colors.accent, alignSelf: 'center', borderRadius: 22, paddingHorizontal: 20, paddingVertical: 13 },
  search: { backgroundColor: colors.panel, color: colors.text, borderRadius: 14, padding: 13, marginBottom: 8 },
});
