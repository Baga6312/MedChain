import { render, screen, waitFor, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { vi, test, expect, beforeEach } from 'vitest'
import RoleDashboard from '../../src/pages/RoleDashboard'
import { useAuth } from '../../src/context/AuthContext'
import { request } from '../../src/services/http'

vi.mock('../../src/context/AuthContext', () => ({ useAuth: vi.fn() }))
vi.mock('../../src/context/NotifyContext', () => ({ useNotify: () => notify }))
vi.mock('../../src/services/http', () => ({ request: vi.fn() }))

const notify = vi.fn()
const patient = { role: 'patient', first_name: 'Ali', email: 'ali@test.com' }
const episode = { id: 4, doctor_name: 'Dr House', status: 'requested', reason: 'Suivi' }

beforeEach(() => {
  vi.clearAllMocks()
  useAuth.mockReturnValue({ user: patient })
  request.mockImplementation((path) => {
    if (path === '/treatment-episodes/') return Promise.resolve([episode])
    if (path === '/doctors/') return Promise.resolve([{ id: 2, name: 'Dr House', specialty: 'Cardiologie' }])
    return Promise.resolve([])
  })
})

test('loads patient treatment request form and episodes', async () => {
  render(<RoleDashboard />)
  expect(await screen.findByRole('heading', { name: 'Bonjour Ali' })).toBeInTheDocument()
  expect(screen.getByText('Demander un traitement')).toBeInTheDocument()
  expect(screen.getByText('Dr House')).toBeInTheDocument()
})

test('submits a treatment request', async () => {
  request.mockImplementation((path, options) => {
    if (path === '/treatment-episodes/') {
      return options ? Promise.resolve({}) : Promise.resolve([episode])
    }
    if (path === '/doctors/') return Promise.resolve([{ id: 2, name: 'Dr House', specialty: 'Cardiologie' }])
    return Promise.resolve([])
  })
  render(<RoleDashboard />)
  await screen.findByText('Dr House')
  await userEvent.selectOptions(screen.getByRole('combobox'), '2')
  await userEvent.type(screen.getByPlaceholderText('Motif'), 'Consultation')
  await userEvent.click(screen.getByRole('button', { name: 'Envoyer la demande' }))
  await waitFor(() => expect(request).toHaveBeenCalledWith('/treatment-episodes/', {
    method: 'POST', json: { doctor: 2, reason: 'Consultation' },
  }))
  expect(notify).toHaveBeenCalledWith('Demande de traitement envoyée.')
})

test('shows a clear error when the patient already has an open treatment with the doctor', async () => {
  const conflict = 'Une demande ou un traitement est déjà ouvert avec ce médecin.'
  request.mockImplementation((path, options) => {
    if (path === '/treatment-episodes/') {
      return options ? Promise.reject(new Error(conflict)) : Promise.resolve([episode])
    }
    if (path === '/doctors/') return Promise.resolve([{ id: 2, name: 'Dr House', specialty: 'Cardiologie' }])
    return Promise.resolve([])
  })

  render(<RoleDashboard />)
  await screen.findByText('Dr House')
  await userEvent.selectOptions(screen.getByRole('combobox'), '2')
  await userEvent.type(screen.getByPlaceholderText('Motif'), 'Consultation')
  await userEvent.click(screen.getByRole('button', { name: 'Envoyer la demande' }))

  await waitFor(() => expect(notify).toHaveBeenCalledWith(conflict, 'danger'))
})

test('requires and submits an outcome for result events', async () => {
  const doctorUser = { role: 'doctor', first_name: 'Dr', email: 'doctor@test.com' }
  const timeline = {
    integrity: { status: 'pending', errors: [], chains: [] },
    phases: [{ id: 1, sequence_number: 1, name: 'phase 1', status: 'pending', summary: '', failure_reason: '' }],
    events: [],
  }
  let savedEvent
  useAuth.mockReturnValue({ user: doctorUser })
  request.mockImplementation((path, options = {}) => {
    if (path === '/treatment-episodes/') return Promise.resolve([episode])
    if (path.endsWith('/events/') && options.method === 'POST') {
      savedEvent = { ...options.json, event_id: 'event-1', treatment_phase: 1 }
      return Promise.resolve(savedEvent)
    }
    if (path.endsWith('/timeline/')) {
      return Promise.resolve({ ...timeline, events: savedEvent ? [savedEvent] : [] })
    }
    if (path.endsWith('/integrity/')) return Promise.resolve(timeline.integrity)
    return Promise.resolve([])
  })

  render(<RoleDashboard />)
  await userEvent.click(await screen.findByRole('button', { name: /Timeline/ }))
  await screen.findByText('Ajouter un événement clinique')
  await userEvent.selectOptions(screen.getAllByRole('combobox')[0], 'result')
  await userEvent.selectOptions(screen.getAllByRole('combobox')[1], '1')

  const outcome = screen.getByRole('combobox', { name: 'Évolution clinique' })
  expect(outcome).toBeRequired()
  await userEvent.selectOptions(outcome, 'recovering')
  await userEvent.type(screen.getByPlaceholderText('Titre'), 'Resultat de demonstration')
  await userEvent.type(screen.getByPlaceholderText('Description'), 'Description de demonstration')
  const eventForm = screen.getByPlaceholderText('Description').closest('form')
  await userEvent.click(within(eventForm).getByRole('button', { name: 'Ajouter' }))

  await waitFor(() => expect(request).toHaveBeenCalledWith('/treatment-episodes/4/events/', {
    method: 'POST',
    json: {
      title: 'Resultat de demonstration',
      description: 'Description de demonstration',
      result: '',
      outcome: 'recovering',
      event_type: 'result',
      treatment_phase: '1',
    },
  }))
  expect(await screen.findByText('Évolution : En amélioration')).toBeInTheDocument()
})

test('loads timeline details when a patient expands an episode', async () => {
  request.mockImplementation((path) => {
    if (path === '/treatment-episodes/') return Promise.resolve([episode])
    if (path === '/doctors/') return Promise.resolve([])
    if (path.endsWith('/timeline/')) return Promise.resolve({ integrity: { status: 'verified', errors: [] }, phases: [], events: [] })
    if (path.endsWith('/integrity/')) return Promise.resolve({ status: 'verified', errors: [] })
    return Promise.resolve([])
  })
  render(<RoleDashboard />)
  await userEvent.click(await screen.findByRole('button', { name: /Timeline/ }))
  expect(await screen.findByText('Enregistrement vérifié')).toBeInTheDocument()
  expect(request).toHaveBeenCalledWith('/treatment-episodes/4/timeline/')
})

test('shows an informational state when an episode has no ledger events yet', async () => {
  const pendingIntegrity = {
    status: 'pending',
    errors: [],
    chains: [{ block_count: 0 }, { block_count: 0 }],
  }
  request.mockImplementation((path) => {
    if (path === '/treatment-episodes/') return Promise.resolve([episode])
    if (path === '/doctors/') return Promise.resolve([])
    if (path.endsWith('/timeline/')) return Promise.resolve({ integrity: pendingIntegrity, phases: [], events: [] })
    if (path.endsWith('/integrity/')) return Promise.resolve(pendingIntegrity)
    return Promise.resolve([])
  })

  render(<RoleDashboard />)
  await userEvent.click(await screen.findByRole('button', { name: /Timeline/ }))

  expect(await screen.findByText('Aucun événement à vérifier')).toBeInTheDocument()
  expect(screen.getByText('La vérification sera disponible après le premier événement clinique.')).toBeInTheDocument()
})
